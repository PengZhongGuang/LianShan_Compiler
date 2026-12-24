// ============================================================
// ir.ls —— 自举编译器第 4 层：中间表示（IR）
//   把语义检查后的 AST 构建成 IR（SoA 池：IrModuleSoA / IrFuncSoA /
//   IrInstSoA / IrBuilder），并提供 IR 指令的 dump。
//   - 5 个生命周期函数：ir_builder_new / ir_module_create /
//     ir_func_create / inst_ensure_cap / func_ensure_cap
//   - build_* 把各类 AST 节点翻译为 IR 指令
// ============================================================
module ir;

import ast_def;
import lexer;
import sema;
import parser;
import util_pure;
import as_lower;

// ★ 2026-12-14（后汇编伪函数）：按字节写汇编文本缓冲（ls_bit8* 别名赋值会按 8 字节宽写）

ls_bit64 g_fsnap[1];
ls_bit64 g_sret_buf[1];      // ★ 2026-12-16：sret 缓冲地址（struct>16 返回值）
ls_bit64 g_qlabel_ptr[1];    // ★ 2026-12-16：限定名调用 label 缓冲（mod:fn）
ls_bit64 g_qlabel_len[1];

// ============================================================
// 全局 const 表（跨模块 open const 共享）
//   dump 多模块时，各模块独立 symtab；main 引用 import 模块的
//   open const 时在当前 symtab 查不到 → 兜底查此表。
//   名字复制到稳定池（各模块 Parser 缓冲区不同，不能存原指针）。
// ============================================================
ls_bit64 g_gc_pool = 0;       // 字节池地址（ls_alloc(65536)），按字节存名字
ls_bit64 g_gc_off[512];       // 每个 const 名字在池中的起始偏移
ls_bit64 g_gc_len[512];       // 名字长度
ls_bit64 g_gc_val[512];       // const 值
ls_bit64 g_gc_n = 0;          // 已收集数量
ls_bit64 g_gc_pool_used = 0;  // 池已用字节

// 全局结构体类型名表（跨模块）：用于判定「结构体指针变量」→ 不进 alias（对齐 C scope_push_pointer）
ls_bit64 g_st_pool = 0;
ls_bit64 g_st_off[512];
ls_bit64 g_st_len[512];
ls_bit64 g_st_n = 0;
ls_bit64 g_st_pool_used = 0;

// ★ 2026-12-09 跨模块：sema.ls 的 struct_compute_layout 前向声明（IR 的 SymTab 也需要预计算）
ls_bit64 struct_compute_layout:(SymTab*)st,p:(Parser*)p,d:(ls_bit64)d,sidx:(ls_bit64)sidx;

// ============================================================
// 自举过渡期错误哨兵
//
// 连山没有 NULL，0 是合法值，不能当错误返回：
// - 用 0 当哨兵 → 合法值 0 和错误返回 0 撞车，且写进缓冲区后
//   在 8 字节对齐处呈现为 "0/" 残留（S6.x 期大量踩坑）
// - 用 0 - 1 当哨兵 → ls_bit64 无符号，`x < 0` 恒假，
//   build_expr 的数百条错误返回路径全部静默失效（S9.5 归档）
//
// 现方案：全 1 位模式当哨兵。src1/src2/dst 槽位「无」用 IR_SLOT_NONE。
// 合法值域（vreg 0..1023 / 各种索引）远小于它，不会撞车。
//
// ★ 优化 #3（2026-12-10）：原笼统的 BUILD_ERR 已按语义拆分——槽位空语义改为
//   IR_SLOT_NONE；build_* 失败仍走 0 - 1（见各 build 函数）。BUILD_ERR 常量删除。
// ============================================================
const ls_bit64 IR_SLOT_NONE = 0xFFFFFFFFFFFFFFFF;

// ===== IR 构建状态位（原在 main.ls，C1 收敛：定义放 ir 层，driver 只读取）=====
open bitSort IbStatus {
    IB_OK                     = 0,
    IB_ERR_BUILD_IDENT        = 1,          /* = 1 << 0 */
    IB_ERR_BUILD_BINARY       = 2,          /* = 1 << 1 */
    IB_ERR_BUILD_UNARY        = 4,          /* = 1 << 2 */
    IB_ERR_BUILD_CALL         = 8,          /* = 1 << 3 */
    IB_ERR_BUILD_MEMBER       = 16,         /* = 1 << 4 */
    IB_ERR_BUILD_SUBSCRIPT    = 32,         /* = 1 << 5 */
    IB_ERR_BUILD_ASSIGN       = 64,         /* = 1 << 6 */
    IB_ERR_BUILD_RETURN       = 128,        /* = 1 << 7 */
    IB_ERR_BUILD_VAR_DECL     = 256,        /* = 1 << 8 */
    IB_ERR_BUILD_STMT         = 512,        /* = 1 << 9 */
    IB_ERR_BUILD_FUNC         = 1024,       /* = 1 << 10 */
    IB_ERR_BUILD_MODULE       = 2048,       /* = 1 << 11 */
    IB_ERR_BUILD_ADDR         = 4096,       /* = 1 << 12 */
    IB_ERR_BUILD_DEREF        = 8192,       /* = 1 << 13 */
    IB_ERR_BUILD_FLOAT_LIT    = 16384,      /* = 1 << 14 */
    IB_ERR_BUILD_STRING_LIT   = 32768,      /* = 1 << 15 */
    IB_ERR_BUILD_LOOKUP       = 65536       /* = 1 << 16 ★ 符号解析失败 ≠ 取址失败 */
}



// ============================================================
// IrModuleSoA（每模块一行）
// ============================================================
open bitGroup IrModuleSoA {
    ls_bit64 *name_ptr;
    ls_bit64 *name_len;
    ls_bit64 *funcs_start;       // 本模块 func 索引区间起点
    ls_bit64 *funcs_count;       // 本模块 func 个数
    ls_bit64 n_modules;
    ls_bit64 cap_modules;
}

// ============================================================
// IrFuncSoA（每函数一行）
// 语义照 C 版 IrFunc：
//   next_vreg   = 下一个可用 vreg（0..1023）
//   next_label  = 下一个可用 label
//   head / tail = 首/末条 inst 索引（0 = 无）
//   n_contracts = 契约数
//   func_sig_hash = FNV-1a 64
// ============================================================
open bitGroup IrFuncSoA {
    ls_bit64 *name_ptr;
    ls_bit64 *name_len;
    ls_bit64 *n_params;
    ls_bit64 *n_locals;          // S5.1.1 只清零，S5.2 用
    ls_bit64 *next_vreg;
    ls_bit64 *next_label;
    ls_bit64 *head;
    ls_bit64 *tail;
    ls_bit64 *n_contracts;
    ls_bit64 *func_sig_hash;
    ls_bit64 *vreg_sizes_start;      // 每函数指向 65536 字节块（8192 * 8，对齐 C 版 IR_VREG_CAP=8192）
    ls_bit64 *vreg_is_float_start;   // 每函数指向 65536 字节块（8192 * 8）
    ls_bit64 *vreg_float_bits_start; // ★ 2026-12-13(f32)：每函数 65536 字节块，0=非f32, 32=f32(32位), 64=f64
    ls_bit64 *vreg_is_unsigned_start; // 每函数指向 65536 字节块（8192 * 8，S8.10）
    ls_bit64 *contracts_start;       // 每函数指向 2048 字节块（32 * 64）
    ls_bit64 *asm_text_ptr;          // ★ 2026-12-14（后汇编伪函数）原样汇编文本指针（0=普通函数）
    ls_bit64 *asm_text_len;          // ★ 2026-12-14 上述文本字节数
    ls_bit64 *ret_struct_size;       // ★ 2026-12-16：返回值是结构体时=字节数（0=非结构体）
    ls_bit64 *is_ctor;               // ★ 2026-12-16：模块构造器（open ls_void f() 零参 无参）
    ls_bit64 *is_open;               // ★ 2026-12-20：open 导出（1=导出 .globl；0=私有 .private_extern）
    ls_bit64 *body_hash;             // ★ 2026-12-19（对齐 C 版）：函数体指纹 FNV-1a 64（0 = 未计算）
    ls_bit64 *asm_prog_ptr;          // ★ 2026-12-20（对齐 C 版 asm_prog）：AsInst 数组块地址（0=无）
    ls_bit64 *asm_prog_n;            // ★ 2026-12-20：AsInst 条数
    ls_bit64 n_funcs;
    ls_bit64 cap_funcs;
}

// ============================================================
// IrInstSoA（全局池，所有函数共享；索引从 1 起，0 = NULL）
// 语义照 C 版 IrInst：
//   dst/src1/src2 = -1 表示无
//   label_ptr/len = CALL 函数名 / STR 字符串 / MOV_F 浮点文本
//   next          = 下一条 inst 索引（0 = 尾）
// ============================================================
open bitGroup IrInstSoA {
    ls_bit64 *op;
    ls_bit64 *dst;
    ls_bit64 *src1;
    ls_bit64 *src2;
    ls_bit64 *imm;
    ls_bit64 *label_ptr;
    ls_bit64 *label_len;
    ls_bit64 *next;
    ls_bit64 n_insts;            // 已用（从 1 起；0 = 空）
    ls_bit64 cap_insts;
}

// ============================================================
// IrBuilder（池管理器；S5.1.1 只做生命周期 + 扩容）
//
// 额外槽位（S5.2 才用，S5.1.1 只清零）：
//   st                     = SymTab（S5.2 填）
//   current_func           = 当前 func 索引（0xFFFF = 无）
//   current_func_node      = 当前 FUNC AST id（0 = 无）
//   current_label          = 当前标签（备用）
//   or_chain_end_label     = 最内层 or 链结束标签（0xFFFF = 无）
//   or_chain_next_label    = 当前 or 分支的 next label（stop_or 用）
//   loop_end_label         = for 的结束标签（loopStop 用）
//   status                 = 0 = OK，非 0 = 错误
//   err_msg_ptr / err_len  = 错误消息
// ============================================================
open bitGroup IrBuilder {
    IrModuleSoA *modules;
    IrFuncSoA   *funcs;
    IrInstSoA   *insts;
    ls_bit64     init_cap;

    // S5.2: AST + 符号表
    Parser      *p;
    SymTab      *st;

    // S5.2: 局部变量 → vreg 映射（SoA，作用域链）
    ls_bit64 *var_name_ptr;
    ls_bit64 *var_name_len;
    ls_bit64 *var_vreg;
    ls_bit64 *var_struct_sym;   // 结构体变量指向 SymTab 的 type sym 索引（0 = 非结构体）
    ls_bit64 *var_struct_block; // struct 实体变量的数据块首 vreg（-1=无；实参按值传时 ADDR 它，对齐 C）
    ls_bit64 *var_is_pointer;   // 1 = 指针变量（T* 或 T[]）
    ls_bit64 *var_is_param;     // 1 = 形参（C: 形参进 alias，局部指针不进）
    ls_bit64 *var_n_dims;       // 数组维度数（0 = 非数组）
    ls_bit64 *var_dims_start;   // 每变量一块 64 字节（8 维 × 8）
    ls_bit64 *var_is_dynarr;    // 1 = 动态数组 T arr[]（地址不进 alias）
    ls_bit64 *var_elem_float;   // 1 = 数组/指针元素是浮点（供 build_subscript 标 vreg_is_float）
    ls_bit64 *var_is_f32;       // ★ 2026-12-13(f32)：1 = 变量类型是 ls_bit1_bit8_bit23（单精度）
    ls_bit64 *var_type_ptr;     // ★ 2026-12-16：变量类型名（AST_TYPE 的 name，供 sizeByte(变量) 算宽度）
    ls_bit64 *var_type_len;
    ls_bit64 *var_elem_w;       // ★ 2026-12-16：数组元素字节宽（1/2/4/8；默认 8，对齐 C elem_cell_width）
    ls_bit64 *var_has_header;   // ★ 2026-12-16：柔性数组带 header（sizeByte 走运行期）
    ls_bit64 *var_flex_bound;   // ★ 2026-12-16：柔性数组是否已绑定（防重复申领/隐式申领）
    ls_bit64 *var_alloc_bytes;  // ★ 2026-12-16：T a[] = ls_alloc(N) 定长字节数（编译期）
    ls_bit64 n_vars;
    ls_bit64 cap_vars;

    // S5.2: 作用域链
    ls_bit64 *scope_var_start;
    ls_bit64 *scope_var_end;
    ls_bit64 n_scopes;
    ls_bit64 cap_scopes;

    // S5.2: 上下文
    ls_bit64 current_func;
    ls_bit64 current_func_node;
    ls_bit64 current_label;
    ls_bit64 or_chain_end_label;
    ls_bit64 or_chain_next_label;
    ls_bit64 loop_end_label;
    ls_bit64 status;
    ls_bit64 err_msg_ptr;
    ls_bit64 err_msg_len;

    // ★ 2026-12-03（对齐 C VarScope.alias_vregs）：变量本身的 vreg 白名单
    ls_bit64 *alias_vregs;      // 8192 * 8（对齐 C VarScope.alias_vregs）
    ls_bit64 alias_n;
    // ★ 2026-12-03（对齐 C VarScope.alias_n）：scope 出栈时 alias 截断回起点
    ls_bit64 *alias_scope_start;
    ls_bit64 n_alias_scopes;
    ls_bit64 cap_alias_scopes;

    // ★ 2026-12-08：模块级变量（全局）表（从 codegen 去重时迁来，GLOBAL 机制归 IR 层）
    //   IR_GLOBAL 表示「取全局变量地址」，codegen 发 lea __ls_g_<name>(%rip)，.bss 留槽位
    ls_bit64 *gvar_name_ptr;
    ls_bit64 *gvar_name_len;
    ls_bit64 *gvar_sym_len;     // "__ls_g_" + name 的长度
    ls_bit64 *gvar_is_float;
    ls_bit64 *gvar_is_ptr;
    ls_bit64 *gvar_bytes;       // 该全局变量在 .bss 占多少字节（数组=元素数×8；标量=8）
    ls_bit64 *gvar_has_init;    // ★ 2026-12-15：1 = 有整数字面量初值（对标 C 版 gg->has_init）
    ls_bit64 *gvar_init_val;    // ★ 2026-12-15：初值（有 has_init 时有效）
    ls_bit64 *gvar_struct_sym;  // ★ 2026-12-15：结构体类型的全局变量→SymTab 结构体 sym 索引+1（0 = 非结构体）
    ls_bit64 n_gvars;
    ls_bit64 cap_gvars;
}

// ============================================================
// Token SoA getter
// ============================================================

ls_bit64 var_ensure_cap:(IrBuilder*)ib{
    or (ib.n_vars < ib.cap_vars) { return 0; };
    ls_bit64 new_cap = ib.cap_vars * 2;
    or (new_cap == 0) { new_cap = 16; };
    ls_bit64 old_bytes = ib.cap_vars * 8;
    ls_bit64 new_bytes = new_cap * 8;
    ib.var_name_ptr   = ir_grow_arr:ib.var_name_ptr,old_bytes:old_bytes,new_bytes:new_bytes;
    ib.var_name_len   = ir_grow_arr:ib.var_name_len,old_bytes:old_bytes,new_bytes:new_bytes;
    ib.var_vreg       = ir_grow_arr:ib.var_vreg,old_bytes:old_bytes,new_bytes:new_bytes;
    ib.var_struct_sym = ir_grow_arr:ib.var_struct_sym,old_bytes:old_bytes,new_bytes:new_bytes;
    ib.var_struct_block = ir_grow_arr:ib.var_struct_block,old_bytes:old_bytes,new_bytes:new_bytes;
    ib.var_is_pointer = ir_grow_arr:ib.var_is_pointer,old_bytes:old_bytes,new_bytes:new_bytes;
    ib.var_is_param   = ir_grow_arr:ib.var_is_param,old_bytes:old_bytes,new_bytes:new_bytes;
    ib.var_n_dims     = ir_grow_arr:ib.var_n_dims,old_bytes:old_bytes,new_bytes:new_bytes;
    ib.var_dims_start = ir_grow_arr:ib.var_dims_start,old_bytes:old_bytes,new_bytes:new_bytes;
    ib.var_is_dynarr  = ir_grow_arr:ib.var_is_dynarr,old_bytes:old_bytes,new_bytes:new_bytes;
    ib.var_elem_float = ir_grow_arr:ib.var_elem_float,old_bytes:old_bytes,new_bytes:new_bytes;
    ib.var_is_f32    = ir_grow_arr:ib.var_is_f32,old_bytes:old_bytes,new_bytes:new_bytes;
    ib.var_type_ptr  = ir_grow_arr:ib.var_type_ptr,old_bytes:old_bytes,new_bytes:new_bytes;
    ib.var_type_len  = ir_grow_arr:ib.var_type_len,old_bytes:old_bytes,new_bytes:new_bytes;
    ib.var_elem_w    = ir_grow_arr:ib.var_elem_w,old_bytes:old_bytes,new_bytes:new_bytes;
    ib.var_has_header = ir_grow_arr:ib.var_has_header,old_bytes:old_bytes,new_bytes:new_bytes;
    ib.var_flex_bound = ir_grow_arr:ib.var_flex_bound,old_bytes:old_bytes,new_bytes:new_bytes;
    ib.var_alloc_bytes = ir_grow_arr:ib.var_alloc_bytes,old_bytes:old_bytes,new_bytes:new_bytes;
    ib.cap_vars = new_cap;
    return 0;
}

ls_bit64 scope_ensure_cap_ib:(IrBuilder*)ib{
    or (ib.n_scopes < ib.cap_scopes) { return 0; };
    ls_bit64 new_cap = ib.cap_scopes * 2;
    or (new_cap == 0) { new_cap = 8; };
    ls_bit64 old_bytes = ib.cap_scopes * 8;
    ls_bit64 new_bytes = new_cap * 8;
    ib.scope_var_start = ir_grow_arr:ib.scope_var_start,old_bytes:old_bytes,new_bytes:new_bytes;
    ib.scope_var_end   = ir_grow_arr:ib.scope_var_end,old_bytes:old_bytes,new_bytes:new_bytes;
    ib.cap_scopes = new_cap;
    return 0;
}

ls_bit64 scope_push:(IrBuilder*)ib{
    scope_ensure_cap_ib:ib;
    ls_bit64 idx = ib.n_scopes;
    ls_bit64 *ss[] = ib.scope_var_start;
    ls_bit64 *se[] = ib.scope_var_end;
    ss[idx] = ib.n_vars;
    se[idx] = ib.n_vars;
    ib.n_scopes = idx + 1;
    // alias 起点入栈
    or (ib.n_alias_scopes < ib.cap_alias_scopes) {
        ls_bit64 *asst = ib.alias_scope_start;
        asst[ib.n_alias_scopes] = ib.alias_n;
        ib.n_alias_scopes = ib.n_alias_scopes + 1;
    };
    return 0;
}

ls_bit64 scope_pop:(IrBuilder*)ib{
    or (ib.n_scopes == 0) { return 0; };
    ls_bit64 idx = ib.n_scopes - 1;
    ls_bit64 *se[] = ib.scope_var_end;
    se[idx] = ib.n_vars;
    ib.n_scopes = ib.n_scopes - 1;
    // 不做 alias 截断（连山版 scope 链与 C 的 VarScope 链不等价，
    //   截断会误删外层变量；用 var_is_alias 全表扫代替，见下方说明）
    return 0;
}

//长期修法：S5.4 之后单独立项修 src/codegen/codegen_x86_64.c 的 6+ 参数栈传，修好后可以恢复 var_insert 8 参数。现在先用 var_set_* 绕过。
ls_bit64 var_insert:(IrBuilder*)ib,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,vreg:(ls_bit64)vreg,is_pointer:(ls_bit64)is_pointer{
    var_ensure_cap:ib;
    ls_bit64 idx = ib.n_vars;
    ls_bit64 *vnp[] = ib.var_name_ptr;
    ls_bit64 *vnl[] = ib.var_name_len;
    ls_bit64 *vvr[] = ib.var_vreg;
    ls_bit64 *vss[] = ib.var_struct_sym;
    ls_bit64 *vsb[] = ib.var_struct_block;
    ls_bit64 *vip[] = ib.var_is_pointer;
    ls_bit64 *vnd[] = ib.var_n_dims;
    ls_bit64 *vds[] = ib.var_dims_start;
    ls_bit64 *vpm[] = ib.var_is_param;
    ls_bit64 *vda[] = ib.var_is_dynarr;
    ls_bit64 *vef[] = ib.var_elem_float;
    ls_bit64 *vif[] = ib.var_is_f32;
    ls_bit64 *vtpv[] = ib.var_type_ptr;
    ls_bit64 *vtlv[] = ib.var_type_len;
    vnp[idx] = name_ptr;
    vnl[idx] = name_len;
    vvr[idx] = vreg;
    vss[idx] = 0;
    vsb[idx] = (ls_bit64)-1;   // ★ 2026-12-16 A-15：数组元素禁止直接写负常量（须先强转）
    vip[idx] = is_pointer;
    vnd[idx] = 0;
    vds[idx] = 0;
    vpm[idx] = 0;
    vda[idx] = 0;
    vef[idx] = 0;
    vif[idx] = 0;
    vtpv[idx] = 0;
    vtlv[idx] = 0;
    ls_bit64 *vew[] = ib.var_elem_w;
    vew[idx] = 8;
    ls_bit64 *vhh[] = ib.var_has_header;
    vhh[idx] = 0;
    ls_bit64 *vfb[] = ib.var_flex_bound;
    vfb[idx] = 0;
    ls_bit64 *vab[] = ib.var_alloc_bytes;
    vab[idx] = 0;
    ib.n_vars = idx + 1;
    // ★ 2026-12-03（对齐 C scope_push 里的 scope_alias_vreg）：变量 vreg 入白名单
    // ⚠️ 连山坑（2026-12-03 实测）：`ib.alias_vregs[ib.alias_n] = v` 这种
    //   「结构体字段数组 + 下标」会写坏结构体本身。必须先取到局部指针变量。
    // ★ 2026-12-03：变量 vreg 永久留在 var_vreg 表里（见 var_is_alias 的全表扫说明）

    return idx;
}
// ★ 2026-12-16：设置数组元素宽度（对齐 C elem_cell_width）
ls_bit64 var_set_elem_w:(IrBuilder*)ib,var_idx:(ls_bit64)var_idx,w:(ls_bit64)w{
    or (var_idx < 0 || var_idx >= ib.n_vars) { return 0; };
    ls_bit64 *vew[] = ib.var_elem_w;
    vew[var_idx] = w;
    return 0;
}

// 补充结构体信息（S5.3：build_var_decl 结构体分支用）
ls_bit64 var_set_struct:(IrBuilder*)ib,var_idx:(ls_bit64)var_idx,struct_sym:(ls_bit64)struct_sym{
    or (var_idx < 0 || var_idx >= ib.n_vars) { return 0; };
    ls_bit64 *vss[] = ib.var_struct_sym;
    vss[var_idx] = struct_sym + 1;
    return 0;
}
// ★ 2026-12-13（修 float 数组元素 read-back）：设置变量「元素是否为浮点」
ls_bit64 var_set_elem_float:(IrBuilder*)ib,var_idx:(ls_bit64)var_idx,v:(ls_bit64)v{
    or (var_idx < 0 || var_idx >= ib.n_vars) { return 0; };
    ls_bit64 *vef[] = ib.var_elem_float;
    vef[var_idx] = v;
    return 0;
}
// ★ 2026-12-13（f32）：设置变量是否为单精度
ls_bit64 var_set_is_f32:(IrBuilder*)ib,var_idx:(ls_bit64)var_idx,v:(ls_bit64)v{
    or (var_idx < 0 || var_idx >= ib.n_vars) { return 0; };
    ls_bit64 *vif[] = ib.var_is_f32;
    vif[var_idx] = v;
    return 0;
}
ls_bit64 var_get_is_f32:(IrBuilder*)ib,var_idx:(ls_bit64)var_idx{
    or (var_idx < 0 || var_idx >= ib.n_vars) { return 0; };
    ls_bit64 *vif[] = ib.var_is_f32;
    return vif[var_idx];
}
// ★ 2026-12-16：记录变量类型名（AST_TYPE 的 name）
ls_bit64 var_set_type:(IrBuilder*)ib,var_idx:(ls_bit64)var_idx,type_ptr:(ls_bit64)type_ptr,type_len:(ls_bit64)type_len{
    or (var_idx < 0 || var_idx >= ib.n_vars) { return 0; };
    ls_bit64 *vtpv[] = ib.var_type_ptr;
    ls_bit64 *vtlv[] = ib.var_type_len;
    vtpv[var_idx] = type_ptr;
    vtlv[var_idx] = type_len;
    return 0;
}
// dims_ptr：各维大小的块地址（ls_alloc(64) 的 8 个 ls_bit64）
ls_bit64 var_set_array:(IrBuilder*)ib,var_idx:(ls_bit64)var_idx,n_dims:(ls_bit64)n_dims,dims_ptr:(ls_bit64)dims_ptr{
    or (var_idx < 0 || var_idx >= ib.n_vars) { return 0; };
    ls_bit64 *vnd[] = ib.var_n_dims;
    ls_bit64 *vds[] = ib.var_dims_start;
    vnd[var_idx] = n_dims;
    or (n_dims > 0 && dims_ptr != 0) {
        vds[var_idx] = dims_ptr;
    };
    or (n_dims == 0 || dims_ptr == 0) {
        vds[var_idx] = 0;
    };
    return 0;
}


// ★ 2026-12-10 (C2)：所有「索引/下标或哨兵」查询的返回谓词。
//   返回类型改回 ls_bit64（C2 铁律：禁 ls_bit64_symbol 接收索引或哨兵），
//   哨兵一律用显式常量 VAR_NOT_FOUND（全 1 位 = 0xFFFF...FF），判空用 `== VAR_NOT_FOUND`。
//   禁再写 `< 0` / `>= 0`（无符号恒假/恒真）。
const ls_bit64 VAR_NOT_FOUND = 0xFFFFFFFFFFFFFFFF;

// 查局部变量（从内层到外层），返回 vreg；未找到返回 VAR_NOT_FOUND
ls_bit64 var_lookup:(IrBuilder*)ib,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len{
    ls_bit64 d = ib.n_scopes;
    loop (; d > 0 ; ; ;) {
        d = d - 1;
        ls_bit64 j = ib.n_vars;
        loop (; j > 0 ; ; ;) {
            j = j - 1;
            ls_bit64 *ss[] = ib.scope_var_start;
            ls_bit64 *se[] = ib.scope_var_end;
            
            // or (j >= ss[d] && j < se[d]) {
            or (j >= ss[d] && j < ib.n_vars) {//临时测试
                ls_bit64 *vnl[] = ib.var_name_len;
                or (vnl[j] == name_len) {
                    ls_bit64 *vnp[] = ib.var_name_ptr;
                    or ((str_eq:vnp[j],len:name_len,lit:name_ptr,lit_len:name_len) == 1) {
                        ls_bit64 *vvr[] = ib.var_vreg;
                        return vvr[j];
                    };
                };
            };
        };
    };
    return VAR_NOT_FOUND;
}

// 查局部变量的完整信息（返回 var 索引，未找到返回 VAR_NOT_FOUND）
ls_bit64 var_lookup_idx:(IrBuilder*)ib,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len{
    ls_bit64 d = ib.n_scopes;
    loop (; d > 0 ; ; ;) {
        d = d - 1;
        ls_bit64 j = ib.n_vars;
        loop (; j > 0 ; ; ;) {
            j = j - 1;
            ls_bit64 *ss[] = ib.scope_var_start;
            or (j >= ss[d] && j < ib.n_vars) {
                ls_bit64 *vnl[] = ib.var_name_len;
                or (vnl[j] == name_len) {
                    ls_bit64 *vnp[] = ib.var_name_ptr;
                    or ((str_eq:vnp[j],len:name_len,lit:name_ptr,lit_len:name_len) == 1) {
                        return j;
                    };
                };
            };
        };
    };
    return VAR_NOT_FOUND;
}

// ============================================================
// ★ 2026-12-10 (L1)：负值/越界防御。
//   old_bytes / new_bytes 都是长度（ls_bit64 无符号语义），这里用 ls_bit64_size
//   做有符号比较，挡住「负数当字节数传给 ls_memcpy → 超大 unsigned → 越界复制」。
//   规则：new_bytes < 0 → 返回旧块（不分配）；old_bytes < 0 → 整段视为空；拷贝量取 min(old,new)。
open ls_mem * ir_grow_arr:(ls_bit64*)old,old_bytes:(ls_bit64)old_bytes,new_bytes:(ls_bit64)new_bytes{
    ls_bit64 ov = old;
    ls_bit64_size nb = new_bytes;
    ls_bit64_size ob = old_bytes;
    or (nb < 0) { return old; };          // 非法新长度：不扩容，保旧块
    ls_mem *np = ls_alloc:new_bytes;
    ls_bit64 npv = np;
    or (ov != 0 && ob > 0) {
        ls_bit64 _d = npv;
        ls_bit64 _s = ov;
        ls_bit64 _n = old_bytes;
        or (ob > nb) { _n = new_bytes; }; // 拷贝量不得超过新块容量
        ls_memcpy:_d,src:_s,n:_n;
    };
    return np;
}

ls_bit64 inst_ensure_cap:(IrBuilder*)ib{
    IrInstSoA *is = ib.insts;
    or (is.n_insts + 1 < is.cap_insts) { return 0; };
    ls_bit64 new_cap = is.cap_insts * 2;
    ls_bit64 old_bytes = is.cap_insts * 8;
    ls_bit64 new_bytes = new_cap * 8;

    is.op        = ir_grow_arr:is.op,old_bytes:old_bytes,new_bytes:new_bytes;
    is.dst       = ir_grow_arr:is.dst,old_bytes:old_bytes,new_bytes:new_bytes;
    is.src1      = ir_grow_arr:is.src1,old_bytes:old_bytes,new_bytes:new_bytes;
    is.src2      = ir_grow_arr:is.src2,old_bytes:old_bytes,new_bytes:new_bytes;
    is.imm       = ir_grow_arr:is.imm,old_bytes:old_bytes,new_bytes:new_bytes;
    is.label_ptr = ir_grow_arr:is.label_ptr,old_bytes:old_bytes,new_bytes:new_bytes;
    is.label_len = ir_grow_arr:is.label_len,old_bytes:old_bytes,new_bytes:new_bytes;
    is.next      = ir_grow_arr:is.next,old_bytes:old_bytes,new_bytes:new_bytes;
    is.cap_insts = new_cap;
    return 0;
}

// 扩容：IrFunc SoA（ir_func_create 内部调用）
ls_bit64 func_ensure_cap:(IrBuilder*)ib{
    IrFuncSoA *fs = ib.funcs;
    or (fs.n_funcs < fs.cap_funcs) { return 0; };
    ls_bit64 new_cap = fs.cap_funcs * 2;
    ls_bit64 old_bytes = fs.cap_funcs * 8;
    ls_bit64 new_bytes = new_cap * 8;

    fs.name_ptr             = ir_grow_arr:fs.name_ptr,old_bytes:old_bytes,new_bytes:new_bytes;
    fs.name_len             = ir_grow_arr:fs.name_len,old_bytes:old_bytes,new_bytes:new_bytes;
    fs.n_params             = ir_grow_arr:fs.n_params,old_bytes:old_bytes,new_bytes:new_bytes;
    fs.n_locals             = ir_grow_arr:fs.n_locals,old_bytes:old_bytes,new_bytes:new_bytes;
    fs.next_vreg            = ir_grow_arr:fs.next_vreg,old_bytes:old_bytes,new_bytes:new_bytes;
    fs.next_label           = ir_grow_arr:fs.next_label,old_bytes:old_bytes,new_bytes:new_bytes;
    fs.head                 = ir_grow_arr:fs.head,old_bytes:old_bytes,new_bytes:new_bytes;
    fs.tail                 = ir_grow_arr:fs.tail,old_bytes:old_bytes,new_bytes:new_bytes;
    fs.n_contracts          = ir_grow_arr:fs.n_contracts,old_bytes:old_bytes,new_bytes:new_bytes;
    fs.func_sig_hash        = ir_grow_arr:fs.func_sig_hash,old_bytes:old_bytes,new_bytes:new_bytes;
    fs.vreg_sizes_start     = ir_grow_arr:fs.vreg_sizes_start,old_bytes:old_bytes,new_bytes:new_bytes;
    fs.vreg_is_float_start  = ir_grow_arr:fs.vreg_is_float_start,old_bytes:old_bytes,new_bytes:new_bytes;
    fs.vreg_float_bits_start = ir_grow_arr:fs.vreg_float_bits_start,old_bytes:old_bytes,new_bytes:new_bytes;
    fs.vreg_is_unsigned_start = ir_grow_arr:fs.vreg_is_unsigned_start,old_bytes:old_bytes,new_bytes:new_bytes;
    fs.contracts_start      = ir_grow_arr:fs.contracts_start,old_bytes:old_bytes,new_bytes:new_bytes;
    fs.asm_text_ptr         = ir_grow_arr:fs.asm_text_ptr,old_bytes:old_bytes,new_bytes:new_bytes;
    fs.asm_text_len         = ir_grow_arr:fs.asm_text_len,old_bytes:old_bytes,new_bytes:new_bytes;
    fs.ret_struct_size      = ir_grow_arr:fs.ret_struct_size,old_bytes:old_bytes,new_bytes:new_bytes;
    fs.is_ctor              = ir_grow_arr:fs.is_ctor,old_bytes:old_bytes,new_bytes:new_bytes;
    fs.is_open              = ir_grow_arr:fs.is_open,old_bytes:old_bytes,new_bytes:new_bytes;
    fs.body_hash            = ir_grow_arr:fs.body_hash,old_bytes:old_bytes,new_bytes:new_bytes;
    fs.asm_prog_ptr         = ir_grow_arr:fs.asm_prog_ptr,old_bytes:old_bytes,new_bytes:new_bytes;
    fs.asm_prog_n           = ir_grow_arr:fs.asm_prog_n,old_bytes:old_bytes,new_bytes:new_bytes;
    fs.cap_funcs = new_cap;
    return 0;
}









// 创建 IrBuilder（初始化所有 SoA）
open IrBuilder * ir_builder_new:(ls_bit64)init_cap{
    ls_mem *ibm = ls_alloc:512;
    IrBuilder *ib = ibm;

    // ===== 3 个 SoA =====
    ls_mem *mm = ls_alloc:512;
    ib.modules = mm;
    ls_mem *fm = ls_alloc:512;
    ib.funcs = fm;
    ls_mem *im = ls_alloc:512;
    ib.insts = im;

    // alias vreg 白名单（C 版 VarScope.alias_vregs[SCOPE_ALIAS_CAP]）
    ib.alias_vregs = ls_alloc:(8192 * 8);
    ib.alias_n = 0;
    ib.alias_scope_start = ls_alloc:(1024 * 8);
    ib.n_alias_scopes = 0;
    ib.cap_alias_scopes = 1024;

    ls_bit64 bytes = init_cap * 8;

    // ===== IrModuleSoA =====
    IrModuleSoA *ms = ib.modules;
    ms.name_ptr     = ls_alloc:bytes;
    ms.name_len     = ls_alloc:bytes;
    ms.funcs_start  = ls_alloc:bytes;
    ms.funcs_count  = ls_alloc:bytes;
    ms.n_modules    = 0;
    ms.cap_modules  = init_cap;

    // ===== IrFuncSoA =====
    IrFuncSoA *fs = ib.funcs;
    fs.name_ptr             = ls_alloc:bytes;
    fs.name_len             = ls_alloc:bytes;
    fs.n_params             = ls_alloc:bytes;
    fs.n_locals             = ls_alloc:bytes;
    fs.next_vreg            = ls_alloc:bytes;
    fs.next_label           = ls_alloc:bytes;
    fs.head                 = ls_alloc:bytes;
    fs.tail                 = ls_alloc:bytes;
    fs.n_contracts          = ls_alloc:bytes;
    fs.func_sig_hash        = ls_alloc:bytes;
    fs.vreg_sizes_start     = ls_alloc:bytes;
    fs.vreg_is_float_start  = ls_alloc:bytes;
    fs.vreg_float_bits_start = ls_alloc:bytes;
    fs.vreg_is_unsigned_start = ls_alloc:bytes;
    fs.contracts_start      = ls_alloc:bytes;
    fs.asm_text_ptr         = ls_alloc:bytes;
    fs.asm_text_len         = ls_alloc:bytes;
    fs.ret_struct_size      = ls_alloc:bytes;
    fs.is_ctor              = ls_alloc:bytes;
    fs.is_open              = ls_alloc:bytes;
    fs.body_hash            = ls_alloc:bytes;
    fs.asm_prog_ptr         = ls_alloc:bytes;
    fs.asm_prog_n           = ls_alloc:bytes;
    fs.n_funcs              = 0;
    fs.cap_funcs            = init_cap;

    // ===== IrInstSoA =====
    // 注意：n_insts 从 0 起，但 inst 索引从 1 起用，所以 cap 要 +1
    IrInstSoA *is = ib.insts;
    ls_bit64 icap = init_cap + 1;
    ls_bit64 ibytes = icap * 8;
    is.op        = ls_alloc:ibytes;
    is.dst       = ls_alloc:ibytes;
    is.src1      = ls_alloc:ibytes;
    is.src2      = ls_alloc:ibytes;
    is.imm       = ls_alloc:ibytes;
    is.label_ptr = ls_alloc:ibytes;
    is.label_len = ls_alloc:ibytes;
    is.next      = ls_alloc:ibytes;
    is.n_insts   = 0;
    is.cap_insts = icap;

    // ===== 其他 =====
    ib.init_cap             = init_cap;
    ib.st                   = 0;

    // S5.2: var_map / scope 初始化
    ib.p = 0;
    ib.var_name_ptr = 0;
    ib.var_type_ptr = 0;
    ib.var_type_len = 0;
    ib.var_elem_w = 0;
    ib.var_has_header = 0;
    ib.var_flex_bound = 0;
    ib.var_alloc_bytes = 0;
    ib.var_name_len = 0;
    ib.var_vreg = 0;
    ib.var_struct_sym = 0;
    ib.var_struct_block = 0;
    ib.var_is_pointer = 0;
    ib.var_is_param = 0;
    ib.var_n_dims = 0;
    ib.var_elem_float = 0;
    ib.var_is_f32 = 0;
    ib.var_dims_start = 0;
    ib.n_vars = 0;
    ib.cap_vars = 0;
    ib.scope_var_start = 0;
    ib.scope_var_end = 0;
    ib.n_scopes = 0;
    ib.cap_scopes = 0;

    ib.current_func         = 65535;
    ib.current_func_node    = 0;
    ib.current_label        = 0;
    ib.or_chain_end_label   = 65535;
    ib.or_chain_next_label  = 65535;
    ib.loop_end_label       = 65535;
    ib.status               = 0;
    ib.err_msg_ptr          = 0;
    ib.err_msg_len          = 0;

    // ★ 2026-12-08：模块级变量（全局）表初始化
    ls_bit64 gcap = init_cap;
    or (gcap < 16) { gcap = 16; };
    ls_bit64 gbytes = gcap * 8;
    ib.gvar_name_ptr = ls_alloc:gbytes;
    ib.gvar_name_len = ls_alloc:gbytes;
    ib.gvar_sym_len  = ls_alloc:gbytes;
    ib.gvar_is_float = ls_alloc:gbytes;
    ib.gvar_is_ptr   = ls_alloc:gbytes;
    ib.gvar_bytes    = ls_alloc:gbytes;
    ib.gvar_has_init = ls_alloc:gbytes;
    ib.gvar_init_val = ls_alloc:gbytes;
    ib.gvar_struct_sym = ls_alloc:gbytes;
    ib.n_gvars       = 0;
    ib.cap_gvars     = gcap;

    return ib;
}

// ============================================================
// ★ 2026-12-08：模块级变量（全局）支持（从 codegen 去重时迁入 IR 层）
//   IR_GLOBAL 表示「取全局变量地址」，codegen 发 lea sym(%rip)，.bss 留槽位。
// ============================================================

// 生成汇编符号名：__ls_g_<name>，返回长度（同时把名字写进 out_ptr）
open ls_bit64 gvar_sym_name:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,out:(ls_bit64)out{
    ls_bit64 pfx = as_lit:"__ls_g_";
    ls_memcpy:out,src:pfx,n:7;
    ls_memcpy:(out + 7),src:name_ptr,n:name_len;
    return 7 + name_len;
}

// 注册一个模块级变量，返回全局表索引；已存在则复用
open ls_bit64 gvar_insert:(IrBuilder*)ib,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,is_float:(ls_bit64)is_float,is_ptr:(ls_bit64)is_ptr,bytes:(ls_bit64)bytes{
    ls_bit64 *gnp[]  = ib.gvar_name_ptr;
    ls_bit64 *gnl[]  = ib.gvar_name_len;
    ls_bit64 *gsl[]  = ib.gvar_sym_len;
    ls_bit64 *gif[]  = ib.gvar_is_float;
    ls_bit64 *gip[]  = ib.gvar_is_ptr;
    ls_bit64 *gby[]  = ib.gvar_bytes;

    // 已存在就直接复用（前向声明 / 重复扫描）
    ls_bit64 j = 0;
    loop (; j < ib.n_gvars ; j = j + 1 ;0;) {
        or (gnl[j] == name_len) {
            or ((str_eq:gnp[j],len:name_len,lit:name_ptr,lit_len:name_len) == 1) {
                // 已登记：取更大的字节数（前向声明可能先记 8，真实数组声明覆盖）
                or (bytes > gby[j]) { gby[j] = bytes; };
                return j;
            };
        };
    };

    or (ib.n_gvars >= ib.cap_gvars) { return 0 - 1; };
    ls_bit64 gid = ib.n_gvars;
    gnp[gid] = name_ptr;
    gnl[gid] = name_len;
    gsl[gid] = 7 + name_len;      // "__ls_g_" + name
    gif[gid] = is_float;
    gip[gid] = is_ptr;
    gby[gid] = bytes;             // .bss 占字节数
    ls_bit64 *ghi[] = ib.gvar_has_init;
    ls_bit64 *giv[] = ib.gvar_init_val;
    ghi[gid] = 0;                 // ★ 2026-12-15：默认无初值
    giv[gid] = 0;
    ls_bit64 *gss[] = ib.gvar_struct_sym;
    gss[gid] = 0;                 // ★ 2026-12-15：默认非结构体
    ib.n_gvars = gid + 1;
    return gid;
}

// ★ 2026-12-15：给全局变量记结构体类型（struct_sym = SymTab 里 kind==4 的结构体 sym 索引）。
//   按「sym+1」存，0 = 非结构体（对齐 var_struct_sym 约定）。
open ls_bit64 gvar_set_struct:(IrBuilder*)ib,gid:(ls_bit64)gid,struct_sym:(ls_bit64)struct_sym{
    or (gid == 0 - 1) { return 0; };
    ls_bit64 *gss[] = ib.gvar_struct_sym;
    gss[gid] = struct_sym + 1;
    return 0;
}

// ★ 2026-12-15：给已登记的全局变量补初值（整数字面量）。gid 用 gvar_lookup 查。
open ls_bit64 gvar_set_init:(IrBuilder*)ib,gid:(ls_bit64)gid,val:(ls_bit64)val{
    or (gid == 0 - 1) { return 0; };
    ls_bit64 *ghi[] = ib.gvar_has_init;
    ls_bit64 *giv[] = ib.gvar_init_val;
    ghi[gid] = 1;
    giv[gid] = val;
    return 0;
}

// 查找模块级变量，返回全局表索引；找不到返回 VAR_NOT_FOUND
open ls_bit64 gvar_lookup:(IrBuilder*)ib,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len{
    ls_bit64 *gnp[] = ib.gvar_name_ptr;
    ls_bit64 *gnl[] = ib.gvar_name_len;
    ls_bit64 j = 0;
    loop (; j < ib.n_gvars ; j = j + 1 ;0;) {
        or (gnl[j] == name_len) {
            or ((str_eq:gnp[j],len:name_len,lit:name_ptr,lit_len:name_len) == 1) { return j; };
        };
    };
    return VAR_NOT_FOUND;
}

// 发射 IR_GLOBAL（dst = &全局变量符号），label_ptr/len 放汇编符号名 "__ls_g_<name>"
open ls_bit64 ls_ir_emit_global:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,lbl_ptr:(ls_bit64)lbl_ptr,lbl_len:(ls_bit64)lbl_len{
    // IR_GLOBAL = 47（与 C 版 ir.h 对齐）
    ls_bit64 idx = ls_ir_emit:ib,fid:fid,op:47;
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *lp_arr[] = is.label_ptr;
    ls_bit64 *ll_arr[] = is.label_len;
    dst_arr[idx] = dst;
    lp_arr[idx] = lbl_ptr;
    ll_arr[idx] = lbl_len;
    return idx;
}

// 创建 IrModule（返回 module 索引）
// 创建 IrModule（返回 module 索引）
ls_bit64 ir_module_create:(IrBuilder*)ib,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len{
    IrModuleSoA *ms = ib.modules;
    or (ms.n_modules >= ms.cap_modules) {
        // S5.1.1 只 1 个模块，不扩容
        return 0;
    };
    ls_bit64 mid = ms.n_modules;
    ls_bit64 *mp[] = ms.name_ptr;
    ls_bit64 *ml[] = ms.name_len;
    ls_bit64 *mfs[] = ms.funcs_start;
    ls_bit64 *mfc[] = ms.funcs_count;

    // ⚠️ 连山不支持 ib.funcs.n_funcs（p.x.y），先取到局部
    IrFuncSoA *fs2 = ib.funcs;
    ls_bit64 cur_n_funcs = fs2.n_funcs;

    mp[mid]  = name_ptr;
    ml[mid]  = name_len;
    mfs[mid] = cur_n_funcs;      // func 起点 = 当前 func 数
    mfc[mid] = 0;
    ms.n_modules = mid + 1;
    return mid;
}


// 创建 IrFunc（返回 func 索引）
// 语义照 C 版 ls_ir_func_create：
//   next_vreg=0, next_label=0, head=0, tail=0, n_contracts=0, func_sig_hash=0
//   vreg_sizes 块 65536 字节全 0（8192 slots）
//   vreg_is_float 块 65536 字节全 0
//   contracts 块 2048 字节全 0
ls_bit64 ir_func_create:(IrBuilder*)ib,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,n_params:(ls_bit64)n_params{
    func_ensure_cap:ib;

    IrFuncSoA *fs = ib.funcs;
    ls_bit64 fid = fs.n_funcs;

    // 先取所有字段到局部变量（连山规则：不能 ib.fs[i]）
    ls_bit64 *fnp[]   = fs.name_ptr;
    ls_bit64 *fnl[]   = fs.name_len;
    ls_bit64 *fnp2[]  = fs.n_params;
    ls_bit64 *fnl2[]  = fs.n_locals;
    ls_bit64 *fnv[]   = fs.next_vreg;
    ls_bit64 *fnlb[]  = fs.next_label;
    ls_bit64 *fnh[]   = fs.head;
    ls_bit64 *fnt[]   = fs.tail;
    ls_bit64 *fnnc[]  = fs.n_contracts;
    ls_bit64 *fnsh[]  = fs.func_sig_hash;
    ls_bit64 *fnvs[]  = fs.vreg_sizes_start;
    ls_bit64 *fnvf[]  = fs.vreg_is_float_start;
    ls_bit64 *fnvfb[] = fs.vreg_float_bits_start;
    ls_bit64 *fnc[]   = fs.contracts_start;

    fnp[fid]  = name_ptr;
    fnl[fid]  = name_len;
    fnp2[fid] = n_params;
    fnl2[fid] = 0;
    fnv[fid]  = 0;
    fnlb[fid] = 0;
    fnh[fid]  = 0;
    fnt[fid]  = 0;
    fnnc[fid] = 0;
    fnsh[fid] = 0;
    ls_bit64 *fnrss[] = fs.ret_struct_size;
    fnrss[fid] = 0;
    ls_bit64 *fnict[] = fs.is_ctor;
    fnict[fid] = 0;
    ls_bit64 *fnop[] = fs.is_open;
    fnop[fid] = 0;
    ls_bit64 *fnbh[] = fs.body_hash;
    fnbh[fid] = 0;
    ls_bit64 *fnap[] = fs.asm_prog_ptr;
    fnap[fid] = 0;
    ls_bit64 *fnan[] = fs.asm_prog_n;
    fnan[fid] = 0;

    // vreg_sizes 块（8192 * 8 = 65536），全 0（对齐 C 版 IR_VREG_CAP=8192）
    ls_mem *vs = ls_alloc:65536;
    ls_bit64 *vsp[] = vs;
    ls_bit64 i = 0;
    loop (; i < 8192 ; i = i + 1 ;0;) {
        vsp[i] = 0;
    };
    fnvs[fid] = vs;

    // vreg_is_float 块（65536），全 0
    ls_mem *vf = ls_alloc:65536;
    ls_bit64 *vfp[] = vf;
    i = 0;
    loop (; i < 8192 ; i = i + 1 ;0;) {
        vfp[i] = 0;
    };
    fnvf[fid] = vf;

    // vreg_float_bits 块（65536），全 0
    ls_mem *vfb = ls_alloc:65536;
    ls_bit64 *vfbb[] = vfb;
    i = 0;
    loop (; i < 8192 ; i = i + 1 ;0;) {
        vfbb[i] = 0;
    };
    fnvfb[fid] = vfb;

    // vreg_is_unsigned 块（65536），全 0（S8.10）
    ls_mem *vu = ls_alloc:65536;
    ls_bit64 *vup[] = vu;
    i = 0;
    loop (; i < 8192 ; i = i + 1 ;0;) {
        vup[i] = 0;
    };
    ls_bit64 *fnuu[] = fs.vreg_is_unsigned_start;
    fnuu[fid] = vu;

    // contracts 块（32 * 64 = 2048），全 0
    ls_mem *cn = ls_alloc:2048;
    ls_bit64 *cnp[] = cn;
    i = 0;
    loop (; i < 256 ; ; ;) {       // 2048 / 8 = 256
        cnp[i] = 0;
        i = i + 1;
    };
    fnc[fid] = cn;

    // ★ 2026-12-14（后汇编伪函数）：asm_text 默认 0（普通函数）；命中后汇编分支再填
    ls_bit64 *fnatp[] = fs.asm_text_ptr;
    ls_bit64 *fnatl[] = fs.asm_text_len;
    fnatp[fid] = 0;
    fnatl[fid] = 0;

    fs.n_funcs = fid + 1;
    return fid;
}

// ============================================================
// S5.1.4: 把 func 加入模块（照 C 版 ls_ir_module_add_func）
// 语义：mfc[mid]++；func 索引隐式连续（funcs_start[mid] 起）
// ============================================================
ls_bit64 ls_ir_module_add_func:(IrBuilder*)ib,mid:(ls_bit64)mid,fid:(ls_bit64)fid{
    IrModuleSoA *ms = ib.modules;
    ls_bit64 *mfc[] = ms.funcs_count;
    mfc[mid] = mfc[mid] + 1;
    return 0;
}

// ============================================================
// 初始化
// ============================================================
ls_bit64 ls_ir_inst_new:(IrBuilder*)ib{
    IrInstSoA *is = ib.insts;
    inst_ensure_cap:ib;

    ls_bit64 idx = is.n_insts + 1;   // 从 1 起
    is.n_insts = idx;

    // 取字段到局部
    ls_bit64 *op[]        = is.op;
    ls_bit64 *dst[]       = is.dst;
    ls_bit64 *src1[]      = is.src1;
    ls_bit64 *src2[]      = is.src2;
    ls_bit64 *imm[]       = is.imm;
    ls_bit64 *label_ptr[] = is.label_ptr;
    ls_bit64 *label_len[] = is.label_len;
    ls_bit64 *next[]      = is.next;

    // 默认值（照 C 版 ls_ir_emit 的 calloc 语义）
    op[idx]        = 0;       // 0
    dst[idx]       = IR_SLOT_NONE;   // 无 dst（哨兵，非 -1）
    src1[idx]      = IR_SLOT_NONE;
    src2[idx]      = IR_SLOT_NONE;
    imm[idx]       = 0;
    label_ptr[idx] = 0;
    label_len[idx] = 0;
    next[idx]      = 0;

    return idx;
}

// 内部：把 inst 挂到 fn.head/tail（照 C 版 append_inst）
ls_bit64 ir_append_inst:(IrBuilder*)ib,fid:(ls_bit64)fid,inst_idx:(ls_bit64)inst_idx{
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnh[] = fs.head;
    ls_bit64 *fnt[] = fs.tail;

    IrInstSoA *is = ib.insts;
    ls_bit64 *next[] = is.next;

    // inst->next = NULL（0）
    next[inst_idx] = 0;

    or (fnh[fid] == 0) {
        fnh[fid] = inst_idx;
        fnt[fid] = inst_idx;
    };
    or (fnh[fid] != 0 && fnt[fid] != inst_idx) {
        ls_bit64 old_tail = fnt[fid];
        next[old_tail] = inst_idx;
        fnt[fid] = inst_idx;
    };
    return inst_idx;
}

// 发射一条指令（照 C 版 ls_ir_emit）
ls_bit64 ls_ir_emit:(IrBuilder*)ib,fid:(ls_bit64)fid,op:(ls_bit64)op{
    ls_bit64 idx = ls_ir_inst_new:ib;
    IrInstSoA *is = ib.insts;
    ls_bit64 *op_arr[] = is.op;
    op_arr[idx] = op;
    return ir_append_inst:ib,fid:fid,inst_idx:idx;
}

// 发射无操作数指令（照 C 版 ls_ir_emit_simple）
ls_bit64 ls_ir_emit_simple:(IrBuilder*)ib,fid:(ls_bit64)fid,op:(ls_bit64)op{
    return ls_ir_emit:ib,fid:fid,op:op;
}

// 发射一元指令（照 C 版 ls_ir_emit_unary）
ls_bit64 ls_ir_emit_unary:(IrBuilder*)ib,fid:(ls_bit64)fid,op:(ls_bit64)op,dst:(ls_bit64)dst,src1:(ls_bit64)src1{
    ls_bit64 idx = ls_ir_emit:ib,fid:fid,op:op;
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    return idx;
}

// 发射二元指令（照 C 版 ls_ir_emit_binary）
ls_bit64 ls_ir_emit_binary:(IrBuilder*)ib,fid:(ls_bit64)fid,op:(ls_bit64)op,dst:(ls_bit64)dst,src1:(ls_bit64)src1,src2:(ls_bit64)src2{
    ls_bit64 idx = ls_ir_emit:ib,fid:fid,op:op;
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *src2_arr[] = is.src2;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    src2_arr[idx] = src2;
    return idx;
}

// 发射浮点二元指令（照 C 版 ls_ir_emit_float_binary）
ls_bit64 ls_ir_emit_float_binary:(IrBuilder*)ib,fid:(ls_bit64)fid,op:(ls_bit64)op,dst:(ls_bit64)dst,src1:(ls_bit64)src1,src2:(ls_bit64)src2{
    return ls_ir_emit_binary:ib,fid:fid,op:op,dst:dst,src1:src1,src2:src2;
}

// 发射浮点复制（照 C 版 ls_ir_emit_float_mov）
ls_bit64 ls_ir_emit_float_mov:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,src1:(ls_bit64)src1{
    ls_bit64 idx = ls_ir_emit:ib,fid:fid,op:11;
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    return idx;
}

// 发射浮点常量（照 C 版 ls_ir_emit_float_const）
// 文本存 label_ptr/len，codegen 用 strtod 转 double
ls_bit64 ls_ir_emit_float_const:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,text_ptr:(ls_bit64)text_ptr,text_len:(ls_bit64)text_len{
    ls_bit64 idx = ls_ir_emit:ib,fid:fid,op:11;
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[]       = is.dst;
    ls_bit64 *src1_arr[]      = is.src1;
    ls_bit64 *label_ptr_arr[] = is.label_ptr;
    ls_bit64 *label_len_arr[] = is.label_len;
    dst_arr[idx]       = dst;
    src1_arr[idx]      = IR_SLOT_NONE;
    label_ptr_arr[idx] = text_ptr;
    label_len_arr[idx] = text_len;
    return idx;
}

// 发射浮点转整数（照 C 版 ls_ir_emit_float_to_int）
ls_bit64 ls_ir_emit_float_to_int:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,src1:(ls_bit64)src1{
    ls_bit64 idx = ls_ir_emit:ib,fid:fid,op:16;
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    return idx;
}

// ★ 2026-12-13（f32）：发射单精度→双精度（F32_TO_F64，op 52）
ls_bit64 ls_ir_emit_f32_to_f64:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,src1:(ls_bit64)src1{
    ls_bit64 idx = ls_ir_emit:ib,fid:fid,op:52;
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    return idx;
}

// ★ 2026-12-13（f32）：发射双精度→单精度（F64_TO_F32，op 53）
ls_bit64 ls_ir_emit_f64_to_f32:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,src1:(ls_bit64)src1{
    ls_bit64 idx = ls_ir_emit:ib,fid:fid,op:53;
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    return idx;
}

// 发射立即数加法（照 C 版 ls_ir_emit_add_imm）
ls_bit64 ls_ir_emit_add_imm:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,src1:(ls_bit64)src1,imm_val:(ls_bit64)imm_val{
    ls_bit64 idx = ls_ir_emit:ib,fid:fid,op:5;
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *src2_arr[] = is.src2;
    ls_bit64 *imm_arr[] = is.imm;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    src2_arr[idx] = IR_SLOT_NONE;
    imm_arr[idx] = imm_val;
    return idx;
}

// 发射 load（照 C 版 ls_ir_emit_load）
ls_bit64 ls_ir_emit_load:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,addr:(ls_bit64)addr{
    ls_bit64 idx = ls_ir_emit:ib,fid:fid,op:2;
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    dst_arr[idx] = dst;
    src1_arr[idx] = addr;
    return idx;
}

// 发射 store（照 C 版 ls_ir_emit_store）
ls_bit64 ls_ir_emit_store:(IrBuilder*)ib,fid:(ls_bit64)fid,addr:(ls_bit64)addr,val:(ls_bit64)val{
    ls_bit64 idx = ls_ir_emit:ib,fid:fid,op:3;
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    dst_arr[idx] = addr;
    src1_arr[idx] = val;
    return idx;
}

// ★ 2026-12-16（数组元素宽度对齐 C 版）：带宽度 load/store
//   对齐 C 版 ls_ir_emit_load_width / ls_ir_emit_store_width
//   width: 1/2/4/8（8 走原有 imm=0 的 8 字节路径）
ls_bit64 ls_ir_emit_load_width:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,addr:(ls_bit64)addr,w:(ls_bit64)w{
    ls_bit64 idx = ls_ir_emit:ib,fid:fid,op:2;
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *imm_arr[] = is.imm;
    dst_arr[idx] = dst;
    src1_arr[idx] = addr;
    or (w != 8) { imm_arr[idx] = w; };
    return idx;
}

ls_bit64 ls_ir_emit_store_width:(IrBuilder*)ib,fid:(ls_bit64)fid,addr:(ls_bit64)addr,val:(ls_bit64)val,w:(ls_bit64)w{
    ls_bit64 idx = ls_ir_emit:ib,fid:fid,op:3;
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *imm_arr[] = is.imm;
    dst_arr[idx] = addr;
    src1_arr[idx] = val;
    or (w != 8) { imm_arr[idx] = w; };
    return idx;
}

// 发射取地址（照 C 版 ls_ir_emit_addr）
ls_bit64 ls_ir_emit_addr:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,src1:(ls_bit64)src1{
    ls_bit64 idx = ls_ir_emit:ib,fid:fid,op:4;
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    return idx;
}

// 发射整块拷贝（照 C 版 ls_ir_emit_copy_n）：*dst <- *src1，共 bytes 字节
//   src2 语义同 C：1=src1 块内直接放值；2=形参槽（可能块首地址/值块，codegen 查表）；
//                  3=src1 是普通 8 字节值槽，拷其内容
ls_bit64 ls_ir_emit_copy_n:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,src1:(ls_bit64)src1,bytes:(ls_bit64)bytes{
    ls_bit64 idx = ls_ir_emit:ib,fid:fid,op:54;
    or (idx == 0) { return 0; };
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *src2_arr[] = is.src2;
    ls_bit64 *imm_arr[] = is.imm;
    // struct 实体形参拷贝：src1 是形参槽（装块首地址）→ src2=2（对齐 C §6.1）
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    src2_arr[idx] = 2;
    imm_arr[idx] = bytes;
    return idx;
}

// 发射立即数移动（照 C 版 ls_ir_emit_mov_imm）
ls_bit64 ls_ir_emit_mov_imm:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,imm_val:(ls_bit64)imm_val{
    ls_bit64 idx = ls_ir_emit:ib,fid:fid,op:1;
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *imm_arr[] = is.imm;
    dst_arr[idx] = dst;
    src1_arr[idx] = IR_SLOT_NONE;
    imm_arr[idx] = imm_val;
    return idx;
}

// 发射寄存器移动（照 C 版 ls_ir_emit_mov）
// TRUNC：按宽度截断/扩展。imm=宽度字节, src2=有符号(1)还是零扩展(0)
ls_bit64 ls_ir_emit_trunc:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,src1:(ls_bit64)src1,width:(ls_bit64)width,is_signed:(ls_bit64)is_signed{
    ls_bit64 idx = ls_ir_emit:ib,fid:fid,op:49;
    or (idx == 0) { return 0; };
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *src2_arr[] = is.src2;
    ls_bit64 *imm_arr[] = is.imm;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    src2_arr[idx] = is_signed;
    imm_arr[idx] = width;
    return idx;
}

ls_bit64 ls_ir_emit_mov:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,src1:(ls_bit64)src1{
    ls_bit64 idx = ls_ir_emit:ib,fid:fid,op:1;
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *imm_arr[] = is.imm;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    imm_arr[idx] = 0;
    return idx;
}

// 发射标签（照 C 版 ls_ir_emit_label）
ls_bit64 ls_ir_emit_label:(IrBuilder*)ib,fid:(ls_bit64)fid,label:(ls_bit64)label{
    ls_bit64 idx = ls_ir_emit:ib,fid:fid,op:35;
    IrInstSoA *is = ib.insts;
    ls_bit64 *imm_arr[] = is.imm;
    imm_arr[idx] = label;
    return idx;
}

// 发射跳转（照 C 版 ls_ir_emit_jump）
ls_bit64 ls_ir_emit_jump:(IrBuilder*)ib,fid:(ls_bit64)fid,label:(ls_bit64)label{
    ls_bit64 idx = ls_ir_emit:ib,fid:fid,op:36;
    IrInstSoA *is = ib.insts;
    ls_bit64 *imm_arr[] = is.imm;
    imm_arr[idx] = label;
    return idx;
}

// 发射条件跳转 if(cond)（照 C 版 ls_ir_emit_jump_if）
ls_bit64 ls_ir_emit_jump_if:(IrBuilder*)ib,fid:(ls_bit64)fid,cond:(ls_bit64)cond,label:(ls_bit64)label{
    ls_bit64 idx = ls_ir_emit:ib,fid:fid,op:37;
    IrInstSoA *is = ib.insts;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *imm_arr[] = is.imm;
    src1_arr[idx] = cond;
    imm_arr[idx] = label;
    return idx;
}

// 发射条件跳转 if(!cond)（照 C 版 ls_ir_emit_jump_if_not）
ls_bit64 ls_ir_emit_jump_if_not:(IrBuilder*)ib,fid:(ls_bit64)fid,cond:(ls_bit64)cond,label:(ls_bit64)label{
    ls_bit64 idx = ls_ir_emit:ib,fid:fid,op:38;
    IrInstSoA *is = ib.insts;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *imm_arr[] = is.imm;
    src1_arr[idx] = cond;
    imm_arr[idx] = label;
    return idx;
}

// 发射参数（照 C 版 ls_ir_emit_param）
ls_bit64 ls_ir_emit_param:(IrBuilder*)ib,fid:(ls_bit64)fid,idx_param:(ls_bit64)idx_param,src:(ls_bit64)src{
    ls_bit64 idx = ls_ir_emit:ib,fid:fid,op:39;
    IrInstSoA *is = ib.insts;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *imm_arr[] = is.imm;
    src1_arr[idx] = src;
    imm_arr[idx] = idx_param;
    return idx;
}

// 发射调用（照 C 版 ls_ir_emit_call）
ls_bit64 ls_ir_emit_call:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,fname_ptr:(ls_bit64)fname_ptr,fname_len:(ls_bit64)fname_len{
    ls_bit64 idx = ls_ir_emit:ib,fid:fid,op:40;
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[]       = is.dst;
    ls_bit64 *imm_arr[]       = is.imm;
    ls_bit64 *label_ptr_arr[] = is.label_ptr;
    ls_bit64 *label_len_arr[] = is.label_len;
    dst_arr[idx]       = dst;
    imm_arr[idx]       = 0;
    label_ptr_arr[idx] = fname_ptr;
    label_len_arr[idx] = fname_len;
    return idx;
}

// ★ 2026-12-16：把调用返回值 rax:rdx 写到 addr 指的块（struct ≤16 返回值）
//   op 56 = IR_RET16_STORE：src1 = 块地址 vreg，imm = 结构体字节数（>8 才写 rdx）
ls_bit64 ls_ir_emit_ret16_store:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,src1:(ls_bit64)src1,imm:(ls_bit64)imm{
    ls_bit64 idx = ls_ir_emit:ib,fid:fid,op:56;
    IrInstSoA *is2 = ib.insts;
    ls_bit64 *src1_arr[] = is2.src1;
    ls_bit64 *imm_arr[]  = is2.imm;
    src1_arr[idx] = src1;
    imm_arr[idx] = imm;
    return idx;
}

// v3.0：发射调用点契约守卫（照 C 版 ls_ir_emit_contract_check）
//   cond_v = 谓词求值结果 vreg（0 = 违反）
//   arg_v  = 传参 vreg
//   fname  = 被调函数名
//   cond_hash = 谓词文本 hash（诊断用）
ls_bit64 ls_ir_emit_contract_check:(IrBuilder*)ib,fid:(ls_bit64)fid,cond_v:(ls_bit64)cond_v,arg_v:(ls_bit64)arg_v,fname_ptr:(ls_bit64)fname_ptr,fname_len:(ls_bit64)fname_len,cond_hash:(ls_bit64)cond_hash{
    ls_bit64 idx = ls_ir_emit:ib,fid:fid,op:50;
    IrInstSoA *is = ib.insts;
    ls_bit64 *src1_arr[]      = is.src1;
    ls_bit64 *src2_arr[]      = is.src2;
    ls_bit64 *imm_arr[]       = is.imm;
    ls_bit64 *label_ptr_arr[] = is.label_ptr;
    ls_bit64 *label_len_arr[] = is.label_len;
    src1_arr[idx]      = cond_v;
    src2_arr[idx]      = arg_v;
    imm_arr[idx]       = cond_hash;
    label_ptr_arr[idx] = fname_ptr;
    label_len_arr[idx] = fname_len;
    return idx;
}

// v3.0：发射协议打印（--protocol-print）
//   src      = 传参值 vreg
//   fname    = 被调函数名
//   arg_idx  = 传参序号（第几个，从 0 起）
ls_bit64 ls_ir_emit_protocol_print:(IrBuilder*)ib,fid:(ls_bit64)fid,src:(ls_bit64)src,fname_ptr:(ls_bit64)fname_ptr,fname_len:(ls_bit64)fname_len,arg_idx:(ls_bit64)arg_idx{
    ls_bit64 idx = ls_ir_emit:ib,fid:fid,op:51;
    IrInstSoA *is = ib.insts;
    ls_bit64 *src1_arr[]      = is.src1;
    ls_bit64 *imm_arr[]       = is.imm;
    ls_bit64 *label_ptr_arr[] = is.label_ptr;
    ls_bit64 *label_len_arr[] = is.label_len;
    src1_arr[idx]      = src;
    imm_arr[idx]       = arg_idx;
    label_ptr_arr[idx] = fname_ptr;
    label_len_arr[idx] = fname_len;
    return idx;
}

// 发射返回（照 C 版 ls_ir_emit_ret）
// src = -1 表示 void
ls_bit64 ls_ir_emit_ret:(IrBuilder*)ib,fid:(ls_bit64)fid,src:(ls_bit64)src{
    ls_bit64 idx = ls_ir_emit:ib,fid:fid,op:41;
    IrInstSoA *is = ib.insts;
    ls_bit64 *src1_arr[] = is.src1;
    src1_arr[idx] = src;
    return idx;
}

// 发射字符串常量（照 C 版 ls_ir_emit_str）
// 文本存 label_ptr/len，转义由调用方处理
ls_bit64 ls_ir_emit_str:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,str_ptr:(ls_bit64)str_ptr,str_len:(ls_bit64)str_len{
    ls_bit64 idx = ls_ir_emit:ib,fid:fid,op:42;
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[]       = is.dst;
    ls_bit64 *label_ptr_arr[] = is.label_ptr;
    ls_bit64 *label_len_arr[] = is.label_len;
    dst_arr[idx]       = dst;
    label_ptr_arr[idx] = str_ptr;
    label_len_arr[idx] = str_len;
    return idx;
}

// 分配 vreg（照 C 版 ls_ir_new_vreg）
ls_bit64 ls_ir_new_vreg:(IrBuilder*)ib,fid:(ls_bit64)fid{
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnv[]  = fs.next_vreg;
    ls_bit64 *fnvs[] = fs.vreg_sizes_start;

    ls_bit64 v = fnv[fid];
    fnv[fid] = v + 1;

    or (v < 8192) {
        ls_bit64 *vs[] = fnvs[fid];
        vs[v] = 8;
    };
    return v;
}

// 分配 label（照 C 版 ls_ir_new_label）
ls_bit64 ls_ir_new_label:(IrBuilder*)ib,fid:(ls_bit64)fid{
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnlb[] = fs.next_label;
    ls_bit64 v = fnlb[fid];
    fnlb[fid] = v + 1;
    return v;
}

// 设置 vreg 大小（照 C 版 ls_ir_set_vreg_size）
ls_bit64 ls_ir_set_vreg_size:(IrBuilder*)ib,fid:(ls_bit64)fid,vreg:(ls_bit64)vreg,size:(ls_bit64)size{
    or (vreg < 0 || vreg >= 8192) { return 0; };
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnvs[] = fs.vreg_sizes_start;
    ls_bit64 *vs[] = fnvs[fid];
    vs[vreg] = size;
    return 0;
}

// ============================================================
// S5.2: build_expr 系列
// ============================================================

ls_bit64_symbol build_expr:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
ls_bit64_symbol build_binary:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
ls_bit64_symbol build_unary:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
ls_bit64_symbol build_incdec:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
ls_bit64_symbol build_call:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
ls_bit64_symbol build_json_obj:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;


// 整数常量：MOV v, imm
ls_bit64_symbol build_int_lit:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 v = ls_ir_new_vreg:ib,fid:ib.current_func;
    ls_bit64 imm = get_ast_int:p,id:ast_id;
    ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:v,imm_val:imm;
    return v;
}

// 全局 const 表：登记一个 open const（名字复制进池）
ls_bit64 gc_add:(Parser*)p,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,val:(ls_bit64)val{
    or (g_gc_n >= 512) { return 0; };
    or (name_len > 256) { return 0; };
    or (g_gc_pool == 0) { g_gc_pool = ls_alloc:65536; };
    // 去重：同名已存在则覆盖值
    ls_bit64 i = 0;
    loop (; i < g_gc_n ; i = i + 1 ;0;) {
        or (g_gc_len[i] == name_len && (str_eq:(g_gc_pool + g_gc_off[i]),len:name_len,lit:name_ptr,lit_len:name_len) == 1) {
            g_gc_val[i] = val;
            return 1;
        };
    };
    ls_bit64 off = g_gc_pool_used;
    ls_memcpy:(g_gc_pool + off),src:name_ptr,n:name_len;
    g_gc_off[g_gc_n] = off;
    g_gc_len[g_gc_n] = name_len;
    g_gc_val[g_gc_n] = val;
    g_gc_pool_used = off + name_len;
    g_gc_n = g_gc_n + 1;
    return 1;
}

// 全局 const 表：查找，返回 1 并写 out_val；找不到返回 0
ls_bit64 gc_lookup:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,out_val:(ls_bit64*)out_val{
    ls_bit64 i = 0;
    loop (; i < g_gc_n ; i = i + 1 ;0;) {
        or (g_gc_len[i] == name_len && (str_eq:(g_gc_pool + g_gc_off[i]),len:name_len,lit:name_ptr,lit_len:name_len) == 1) {
            out_val[0] = g_gc_val[i];
            return 1;
        };
    };
    return 0;
}

// 标识符
ls_bit64_symbol build_ident:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 name_ptr = get_ast_name_ptr:p,id:ast_id;
    ls_bit64_size name_len = get_ast_name_len:p,id:ast_id;

    // 内置常量
    ls_bit64 _lt = as_lit:"LS_TRUE";
    or ((str_eq:name_ptr,len:name_len,lit:_lt,lit_len:7) == 1) {
        ls_bit64 v = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:v,imm_val:1;
        return v;
    };
    ls_bit64 _lt2 = as_lit:"LS_FALSE";
    or ((str_eq:name_ptr,len:name_len,lit:_lt2,lit_len:8) == 1) {
        ls_bit64 vd6372 = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:vd6372,imm_val:0;
        return vd6372;
    };
    ls_bit64 _lt3 = as_lit:"LS_UNKNOWN";
    or ((str_eq:name_ptr,len:name_len,lit:_lt3,lit_len:10) == 1) {
        ls_bit64 vd6378 = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:vd6378,imm_val:(0 - 1);
        return vd6378;
    };

    // 先查局部变量（var_map）
    // ⚠️ 必须 ls_bit64_symbol：找不到返回 -1，无符号下 v >= 0 恒真
    ls_bit64 vd6385 = var_lookup:ib,name_ptr:name_ptr,name_len:name_len;
    or (vd6385 != VAR_NOT_FOUND) {
        // ★ 2026-12-13（f32）：单精度变量读取时提升为 double（F32_TO_F64），
        //   对齐 C 版：f32 变量存 32 位位模式，参与运算前 cvtss2sd。
        ls_bit64 vidx6386 = var_lookup_idx:ib,name_ptr:name_ptr,name_len:name_len;
        or (vidx6386 != VAR_NOT_FOUND && (var_get_is_f32:ib,var_idx:vidx6386) == 1) {
            ls_bit64 vprom6387 = ls_ir_new_vreg:ib,fid:ib.current_func;
            ls_ir_emit_f32_to_f64:ib,fid:ib.current_func,dst:vprom6387,src1:vd6385;
            vreg_set_float:ib,fid:ib.current_func,vreg:vprom6387;
            return vprom6387;
        };
        return vd6385;
    };

    // 再查 SymTab（模块级 const / enum 值）
    SymTab *st = ib.st;
    or (st != 0) {
        ls_bit64_symbol j = symtab_lookup_global:st,name_ptr:name_ptr,name_len:name_len;
        or (j < st.n_syms) {
            ls_bit64 *sk[]  = st.sym_kind;
            ls_bit64 *scv[] = st.sym_const_val;
            ls_bit64 *shc[] = st.sym_has_const;
            or (sk[j] == 5 && shc[j] == 1) {
                ls_bit64 dv = ls_ir_new_vreg:ib,fid:ib.current_func;
                ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:dv,imm_val:scv[j];
                return dv;
            };
        };
    };

    // 兜底：查全局 const 表（跨模块 open const）
    ls_mem *gco = ls_alloc:8;
    ls_bit64 *gv[] = gco;
    or ((gc_lookup:name_ptr,name_len:name_len,out_val:gv) == 1) {
        ls_bit64 dv2 = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:dv2,imm_val:gv[0];
        return dv2;
    };

    // ★ 2026-12-08：再查模块级变量（全局）→ IR_GLOBAL 取地址 + 按需 LOAD
    //   浮点全局变量必须走浮点路径，否则 protocol 那批用例全跪。
    ls_bit64 gid = gvar_lookup:ib,name_ptr:name_ptr,name_len:name_len;
    or (gid != VAR_NOT_FOUND) {
        ls_bit64 *gsl[] = ib.gvar_sym_len;
        ls_bit64 *gif[] = ib.gvar_is_float;
        ls_bit64_size sym_len = gsl[gid];
        ls_bit64 symb = ls_alloc:(sym_len + 1);
        ls_bit64 sl2 = gvar_sym_name:name_ptr,name_len:name_len,out:symb;
        ls_bit64 addr_v = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_global:ib,fid:ib.current_func,dst:addr_v,lbl_ptr:symb,lbl_len:sl2;
        // ★ 2026-12-16（对齐 C 版）：全局数组名作值 = 块首地址（不是 load 第一个元素）
        ls_bit64 _g_is_arr = 0;
        SymTab *gast = ib.st;
        or (gast != 0) {
            ls_bit64_symbol gaj = symtab_lookup_global:gast,name_ptr:name_ptr,name_len:name_len;
            or (gaj < gast.n_syms) {
                ls_bit64 *gak[] = gast.sym_kind;
                ls_bit64 *gatn[] = gast.sym_type_node;
                ls_bit64 gtn = gatn[gaj];
                or (gak[gaj] == 1 && gtn != 0) {
                    ls_bit64 gasz = ast_get_array_size:p,id:gtn;
                    or (gasz > 0) { _g_is_arr = 1; };
                };
            };
        };
        or (_g_is_arr == 1) { return addr_v; };
        ls_bit64 val_v = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_load:ib,fid:ib.current_func,dst:val_v,addr:addr_v;
        or (gif[gid] == 1) { vreg_set_float:ib,fid:ib.current_func,vreg:val_v; };
        return val_v;
    };

    // ★ 符号解析失败（局部/全局/常量都查不到）→ LOOKUP 专用码
    ib.status = ib.status | IB_ERR_BUILD_LOOKUP;
    return 0 - 1;
}

// 浮点常量：MOV_F v, "text"
ls_bit64_symbol build_float_lit:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 sptr = get_ast_name_ptr:p,id:ast_id;
    ls_bit64 slen = get_ast_name_len:p,id:ast_id;
    ls_bit64 v = ls_ir_new_vreg:ib,fid:ib.current_func;
    ls_ir_emit_float_const:ib,fid:ib.current_func,dst:v,text_ptr:sptr,text_len:slen;
    vreg_set_float:ib,fid:ib.current_func,vreg:v;
    return v;
}

// 字符串常量：STR v, "text"
// ★ 2026-12-20（立项 §4.1 走 A）：把 AST_JSON_OBJ 序列化成 JSON 文本 → 字符串常量 vreg。
//   child 交替存 (key_node, val_node)；key 为 AST_STRING_LIT。
//   val 支持：字符串字面量 / 整数字面量 / 嵌套对象。
ls_bit64_symbol build_json_obj:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *p = ib.p;
    or (ast_id >= p.ast_count) { return 0 - 1; };
    ls_bit64 n = ast_child_count:p,id:ast_id;
    ls_bit64 cap = 64 + n * 96;
    ls_mem *bp = ls_alloc:cap;
    ls_bit64 ba = bp;
    ls_bit64 wp = 0;
    ls_plat_store1:(ba + wp),v:123; wp = wp + 1;   // '{'
    ls_bit64 k = 0;
    loop (; k < n ; k = k + 1 ;0;) {
        ls_bit64 kn = ast_child:p,id:ast_id,i:k;
        ls_bit64 vn = ast_child:p,id:ast_id,i:(k + 1);
        ls_plat_store1:(ba + wp),v:34; wp = wp + 1;   // '"'
        ls_bit64 kp = get_ast_name_ptr:p,id:kn;
        ls_bit64 kl = get_ast_name_len:p,id:kn;
        ls_bit64 kk = 0;
        loop (; kk < kl ; kk = kk + 1 ;0;) {
            ls_bit64 kb = ls_char_at:kp,i:kk;
            ls_plat_store1:(ba + wp),v:kb; wp = wp + 1;
        };
        ls_plat_store1:(ba + wp),v:34; wp = wp + 1;   // '"'
        ls_plat_store1:(ba + wp),v:58; wp = wp + 1;   // ':'
        ls_bit64 vk = get_ast_kind:p,id:vn;
        or (vk == AST_STRING_LIT) {
            ls_plat_store1:(ba + wp),v:34; wp = wp + 1;
            ls_bit64 vp = get_ast_name_ptr:p,id:vn;
            ls_bit64 vl = get_ast_name_len:p,id:vn;
            ls_bit64 vv = 0;
            loop (; vv < vl ; vv = vv + 1 ;0;) {
                ls_bit64 vb = ls_char_at:vp,i:vv;
                ls_plat_store1:(ba + wp),v:vb; wp = wp + 1;
            };
            ls_plat_store1:(ba + wp),v:34; wp = wp + 1;
        } or (vk == AST_INT_LIT) {
            ls_bit64 iv = get_ast_int:p,id:vn;
            ls_bit64 wn = ir_sw_int_to_dec:(ba + wp),cap:24,v:iv;
            wp = wp + wn;
        } or (vk == 41) {
            // 嵌套对象：递归调用构建（子 vreg 的 STR 文本已入 IR，取出复制）
            ls_bit64 sub = build_json_obj:ib,ast_id:vn;
            or (sub < 0) { return 0 - 1; };
            // 查 IR 里 sub 对应的 STR 文本（从后往前找第一条 dst==sub）
            IrInstSoA *is2 = ib.insts;
            ls_bit64 *idst[] = is2.dst;
            ls_bit64 *ilpt[] = is2.label_ptr;
            ls_bit64 *illn[] = is2.label_len;
            ls_bit64 ni = is2.n_insts;
            ls_bit64 sp = 0;
            ls_bit64 sl = 0;
            ls_bit64 z = ni - 1;
            loop (; z > 0 ; z = z - 1 ;0;) {
                or (idst[z] == sub) { sp = ilpt[z]; sl = illn[z]; loopStop; };
            };
            ls_bit64 sb = 0;
            loop (; sb < sl ; sb = sb + 1 ;0;) {
                ls_bit64 sbyte = ls_char_at:sp,i:sb;
                ls_plat_store1:(ba + wp),v:sbyte; wp = wp + 1;
            };
        } or (1) {
            return 0 - 1;
        };
        ls_bit64 more = k + 2;
        or (more < n) {
            ls_plat_store1:(ba + wp),v:44; wp = wp + 1;   // ','
        };
        k = k + 1;
    };
    ls_plat_store1:(ba + wp),v:125; wp = wp + 1;   // '}'
    ls_plat_store1:(ba + wp),v:0; wp = wp + 1;
    ls_bit64 v = ls_ir_new_vreg:ib,fid:ib.current_func;
    ls_ir_emit_str:ib,fid:ib.current_func,dst:v,str_ptr:ba,str_len:wp;
    return v;
}

ls_bit64_symbol build_string_lit:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 sptr = get_ast_name_ptr:p,id:ast_id;
    ls_bit64 slen = get_ast_name_len:p,id:ast_id;
    ls_bit64 v = ls_ir_new_vreg:ib,fid:ib.current_func;
    ls_ir_emit_str:ib,fid:ib.current_func,dst:v,str_ptr:sptr,str_len:slen;
    return v;
}

// 二元表达式
// ★ 对齐 C snapshot_value_scope：变量本身的 vreg 先 MOV 到临时 vreg 再返回
//   C 版用 VarScope 链上的 alias 白名单；连山版 IrBuilder 没有 scope 链，
//   改为查「局部/全局变量绑定表」——变量 vreg 恒在表里，且 vreg 编号只增不复用，
//   所以「查得到 = 是变量本身」是安全的超集近似（临时 vreg 不会进表）。
// ★ 2026-12-03：C 版用 VarScope.alias_vregs 精确白名单，出 scope 即移除。
//   连山版 scope 链（n_scopes/scope_var_start）与 C 的 VarScope 链结构不等价，
//   照搬截断会误删外层变量的 alias（实测 011_nested_for 全程 alias_n 被压到 0）。
//   因而改为「扫全部 var_vreg」：vreg 编号只增不复用，临时 vreg 永不进表，
//   所以「查得到 = 是变量本身」是安全超集（比误删外层变量更接近 C 行为）。
ls_bit64 var_is_alias:(IrBuilder*)ib,v:(ls_bit64)v{
    or (v < 0) { return 0; };
    ls_bit64 i = 0;
    loop (; i < ib.n_vars ; i = i + 1 ;0;) {
        ls_bit64 *vv[] = ib.var_vreg;
        or (vv[i] == v) {
            // ★ 2026-12-03（对齐 C）：C 里「局部指针变量声明」走独立分支 return，
            //   不进 scope_alias_vreg（取比较/二元值前不快照）；但「指针形参」在
            //   param 循环里 scope_alias_vreg 登记，要快照。故：指针 且 非形参 → 不算 alias。
            ls_bit64 *vip[] = ib.var_is_pointer;
            or (vip[i] == 2) { return 0; };   // 本模块结构体指针：不进 alias（对齐 C）
            ls_bit64 *vda3[] = ib.var_is_dynarr;
            or (vda3[i] == 1) { return 0; };  // 动态数组：地址不进 alias
            return 1;
        };
    };
    return 0;
}

// 全局结构体名表：收集
ls_bit64 st_add:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len{
    or (g_st_n >= 512) { return 0; };
    or (name_len > 256) { return 0; };
    or (g_st_pool == 0) { g_st_pool = ls_alloc:65536; };
    ls_bit64 i = 0;
    loop (; i < g_st_n ; i = i + 1 ;0;) {
        or (g_st_len[i] == name_len && (str_eq:(g_st_pool + g_st_off[i]),len:name_len,lit:name_ptr,lit_len:name_len) == 1) {
            return 1;
        };
    };
    ls_bit64 off = g_st_pool_used;
    ls_memcpy:(g_st_pool + off),src:name_ptr,n:name_len;
    g_st_off[g_st_n] = off;
    g_st_len[g_st_n] = name_len;
    g_st_pool_used = off + name_len;
    g_st_n = g_st_n + 1;
    return 1;
}
ls_bit64 st_has:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len{
    or (g_st_pool == 0) { return 0; };
    ls_bit64 i = 0;
    loop (; i < g_st_n ; i = i + 1 ;0;) {
        or (g_st_len[i] == name_len && (str_eq:(g_st_pool + g_st_off[i]),len:name_len,lit:name_ptr,lit_len:name_len) == 1) {
            return 1;
        };
    };
    return 0;
}

ls_bit64 snapshot_value:(IrBuilder*)ib,v:(ls_bit64)v{
    // ⚠️ 连山版：t 必须在最前面声明（or 分支里声明，后面分支看不到）
    ls_bit64 t = 0;
    or ((var_is_alias:ib,v:v) == 0) { t = v; };
    or ((var_is_alias:ib,v:v) == 1) {
        t = ls_ir_new_vreg:ib,fid:ib.current_func;
        or (t >= 0) {
            ls_ir_emit_mov:ib,fid:ib.current_func,dst:t,src1:v;
            or ((vreg_get_float:ib,fid:ib.current_func,vreg:v) == 1) {
                vreg_set_float:ib,fid:ib.current_func,vreg:t;
            };
            // ★ 2026-12-16（对齐 C 版 snapshot_value_scope）：快照也要带上无符号标记
            //   否则 `ls_bit64 a; a / b` 的 lhs 快照 vreg 丢了 unsigned → div 变成 idiv
            or ((vreg_get_unsigned:ib,fid:ib.current_func,vreg:v) == 1) {
                vreg_set_unsigned:ib,fid:ib.current_func,vreg:t,v:1;
            };
            ls_bit64 _sfb = vreg_get_float_bits:ib,fid:ib.current_func,vreg:v;
            or (_sfb != 0) {
                vreg_set_float_bits:ib,fid:ib.current_func,vreg:t,v:_sfb;
            };
        };
    };
    return t;
}

// ============================================================
// 逻辑与/或 短路求值（从 C 版 ir_builder.c build_logical 移植）
//   is_and=1: a && b  a假短路→0
//   is_and=0: a || b  a真短路→1
// ============================================================
ls_bit64_symbol build_logical:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id,is_and:(ls_bit64)is_and{
    Parser *p = ib.p;
    ls_bit64 lhs_id = get_ast_child1:p,id:ast_id;
    ls_bit64 rhs_id = get_ast_child2:p,id:ast_id;

    ls_bit64_symbol lhs = build_expr:ib,ast_id:lhs_id;
    or (lhs < 0) { return 0 - 1; };

    ls_bit64 label_short = ls_ir_new_label:ib,fid:ib.current_func;
    ls_bit64 label_end = ls_ir_new_label:ib,fid:ib.current_func;
    ls_bit64 result = ls_ir_new_vreg:ib,fid:ib.current_func;

    or (is_and == 1) {
        ls_ir_emit_jump_if_not:ib,fid:ib.current_func,cond:lhs,label:label_short;
    };
    or (is_and != 1) {
        ls_ir_emit_jump_if:ib,fid:ib.current_func,cond:lhs,label:label_short;
    };

    ls_bit64_symbol rhs = build_expr:ib,ast_id:rhs_id;
    or (rhs < 0) { return 0 - 1; };

    or (is_and == 1) {
        ls_ir_emit_jump_if_not:ib,fid:ib.current_func,cond:rhs,label:label_short;
        ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:result,imm_val:1;
    };
    or (is_and != 1) {
        ls_ir_emit_jump_if:ib,fid:ib.current_func,cond:rhs,label:label_short;
        ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:result,imm_val:0;
    };

    ls_ir_emit_jump:ib,fid:ib.current_func,label:label_end;

    ls_ir_emit_label:ib,fid:ib.current_func,label:label_short;
    or (is_and == 1) {
        ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:result,imm_val:0;
    };
    or (is_and != 1) {
        ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:result,imm_val:1;
    };

    ls_ir_emit_label:ib,fid:ib.current_func,label:label_end;
    return result;
}


ls_bit64_symbol build_binary:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 lhs_id = get_ast_child1:p,id:ast_id;
    ls_bit64 rhs_id = get_ast_child2:p,id:ast_id;
    ls_bit64 op = get_ast_op:p,id:ast_id;
    // 逻辑与/或：短路求值（对齐 C build_logical）
    or (op == 13) { return build_logical:ib,ast_id:ast_id,is_and:1; };
    or (op == 14) { return build_logical:ib,ast_id:ast_id,is_and:0; };

    ls_bit64_symbol lhs = build_expr:ib,ast_id:lhs_id;
    or (lhs < 0) { return 0 - 1; };
    ls_bit64_symbol rhs = build_expr:ib,ast_id:rhs_id;
    or (rhs < 0) { return 0 - 1; };

    // ★ 2026-12-03（对齐 C snapshot_value_scope）：lhs/rhs 若是「变量本身」的
    //   vreg，必须先 MOV 快照成值。否则 `x < 5` 会被后续语句改 x 污染；
    //   且 C 版 IR 就在此处多一条 MOV（ir_ls-diff 少 1 个 vreg 的直接原因）。
    // lhs 不参与「目标」写回，rhs 才参与。
    // 目标变量是在 build_assign 里按 var_lookup 取（C 的 lookitup_assign）。
    lhs = snapshot_value:ib,v:lhs;
    rhs = snapshot_value:ib,v:rhs;

    // ★ 判断是否浮点
    ls_bit64 lhs_f = vreg_get_float:ib,fid:ib.current_func,vreg:lhs;
    ls_bit64 rhs_f = vreg_get_float:ib,fid:ib.current_func,vreg:rhs;
    ls_bit64 is_float = 0;
    or (lhs_f == 1 || rhs_f == 1) { is_float = 1; };
    ls_bit64 is_cmp = 0;

    ls_bit64 irop = 0;
    or (is_float == 1) {
        or (op == 1) { irop = 12; }
        or (op == 2) { irop = 13; }
        or (op == 3) { irop = 14; }
        or (op == 4) { irop = 15; }
        or (op == 16)  { irop = 17; is_cmp = 1; }
        or (op == 17)  { irop = 18; is_cmp = 1; }
        or (op == 18)  { irop = 19; is_cmp = 1; }
        or (op == 19)  { irop = 20; is_cmp = 1; }
        or (op == 20)  { irop = 21; is_cmp = 1; }
        or (op == 21)  { irop = 22; is_cmp = 1; };
    };
    or (is_float == 0) {
        or (op == 1) { irop = 5; }
        or (op == 2) { irop = 6; }
        or (op == 3) { irop = 7; }
        or (op == 4) { irop = 8; }
        or (op == 5) { irop = 9; }
        or (op == 7) { irop = 23; }
        or (op == 8)  { irop = 24; }
        or (op == 9) { irop = 25; }
        or (op == 11) { irop = 27; }
        or (op == 12) { irop = 28; }
        or (op == 16)  { irop = 29; }
        or (op == 17)  { irop = 30; }
        or (op == 18)  { irop = 31; }
        or (op == 19)  { irop = 32; }
        or (op == 20)  { irop = 33; }
        or (op == 21)  { irop = 34; };
    };
    or (irop == 0) {
        ib.status = ib.status | IB_ERR_BUILD_BINARY;
        return 0 - 1;
    };

    // ★ 浮点运算里若有整数操作数，先 I2F 提升（照 C 版）
    //   否则 codegen 把整数位模式直接塞进 xmm，算出垃圾值
    or (is_float == 1) {
        or (lhs_f == 0) {
            ls_bit64 t = ls_ir_new_vreg:ib,fid:ib.current_func;
            vreg_set_float:ib,fid:ib.current_func,vreg:t;
            ls_ir_emit_unary:ib,fid:ib.current_func,op:48,dst:t,src1:lhs;
            lhs = t;
        };
        or (rhs_f == 0) {
            ls_bit64 t2 = ls_ir_new_vreg:ib,fid:ib.current_func;
            vreg_set_float:ib,fid:ib.current_func,vreg:t2;
            ls_ir_emit_unary:ib,fid:ib.current_func,op:48,dst:t2,src1:rhs;
            rhs = t2;
        };
    };

    ls_bit64 dst = ls_ir_new_vreg:ib,fid:ib.current_func;
    or (is_float == 1 && is_cmp == 0) {
        vreg_set_float:ib,fid:ib.current_func,vreg:dst;   // 浮点结果
    };
    // S8.10：整数结果无符号标记 = 左操作数无符号则无符号
    //   / % < > <= >= 都按左操作数的符号性决定（比较结果本身是 0/1，不影响）
    or (is_float == 0) {
        ls_bit64 lu = vreg_get_unsigned:ib,fid:ib.current_func,vreg:lhs;
        or (lu == 1) {
            vreg_set_unsigned:ib,fid:ib.current_func,vreg:dst,v:1;
        };
    };
    ls_ir_emit_binary:ib,fid:ib.current_func,op:irop,dst:dst,src1:lhs,src2:rhs;
    return dst;
}


// 一元表达式
ls_bit64_symbol build_unary:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 operand_id = get_ast_child1:p,id:ast_id;
    ls_bit64 op = get_ast_op:p,id:ast_id;

    ls_bit64_symbol src = build_expr:ib,ast_id:operand_id;
    or (src < 0) { return 0 - 1; };

    ls_bit64 dst = ls_ir_new_vreg:ib,fid:ib.current_func;
    or (op == 6) {
        // ★ 2026-12-13（修 BUG）：浮点取负不能走整数 NEG（按位取反+1，位模式全废）。
        //   对齐 C 版 build_unary：float 源 → 0.0 - x（SUB_F，op:29）。
        ls_bit64 sfloat = vreg_get_float:ib,fid:ib.current_func,vreg:src;
        or (sfloat == 1) {
            ls_bit64 _fz = ls_ir_new_vreg:ib,fid:ib.current_func;
            ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:_fz,imm_val:0;
            vreg_set_float:ib,fid:ib.current_func,vreg:_fz;
            ls_ir_emit_binary:ib,fid:ib.current_func,op:13,dst:dst,src1:_fz,src2:src;
            vreg_set_float:ib,fid:ib.current_func,vreg:dst;
            return dst;
        };
        ls_ir_emit_unary:ib,fid:ib.current_func,op:10,dst:dst,src1:src;
        vreg_set_unsigned:ib,fid:ib.current_func,vreg:dst,v:0;   // -x 结果按有符号处理
        return dst;
    };
    or (op == 10) {
        ls_ir_emit_unary:ib,fid:ib.current_func,op:26,dst:dst,src1:src;
        return dst;
    };
    or (op == 15) {
        ls_bit64 zero = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:zero,imm_val:0;
        ls_ir_emit_binary:ib,fid:ib.current_func,op:29,dst:dst,src1:src,src2:zero;
        return dst;
    };
    ib.status = ib.status | IB_ERR_BUILD_UNARY;
    return 0 - 1;
}

// ++/--：仅支持简单变量（IDENT）操作数（对齐 C 的 x++ / ++x 最常用形态）
//   x = x ± 1（原地写回），返回：pre → 新值；post → 旧值
ls_bit64_symbol build_member:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
ls_bit64_symbol build_member_addr:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
ls_bit64_symbol build_subscript:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id,addr_only:(ls_bit64)addr_only;
ls_bit64_symbol build_incdec:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 operand_id = get_ast_child1:p,id:ast_id;
    ls_bit64 op = get_ast_op:p,id:ast_id;
    ls_bit64 is_inc = 0;
    or (op == 33 || op == 35) { is_inc = 1; };
    ls_bit64 is_pre = 0;
    or (op == 33 || op == 34) { is_pre = 1; };

    // ★ 2026-12-15：操作数非标识符 → 走通用 lvalue（arr[i]++ / p.x++ / *p++）
    ls_bit64 opk_inc = get_ast_kind:p,id:operand_id;
    or (opk_inc != 26) {
        ls_bit64 ico_addr = 0 - 1;
        or (opk_inc == 22) { ico_addr = build_subscript:ib,ast_id:operand_id,addr_only:1; };
        or (opk_inc == 19) { ico_addr = build_member:ib,ast_id:operand_id; };
        or (opk_inc == 21) {
            ls_bit64 ic_deref_inner = get_ast_child1:p,id:operand_id;
            ico_addr = build_expr:ib,ast_id:ic_deref_inner;
        };
        or (ico_addr == 0 - 1) {
            ib.status = ib.status | IB_ERR_BUILD_UNARY;
            return 0 - 1;
        };
        // ★ 地址型操作数：LOAD → 算新值 → STORE 回地址
        ls_bit64 ic_old = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_load:ib,fid:ib.current_func,dst:ic_old,addr:ico_addr;
        ls_bit64 ic_one = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:ic_one,imm_val:1;
        ls_bit64 ic_new = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_bit64 ic_op = 5;
        or (is_inc == 0) { ic_op = 6; };
        ls_ir_emit_binary:ib,fid:ib.current_func,op:ic_op,dst:ic_new,src1:ic_old,src2:ic_one;
        ls_ir_emit_store:ib,fid:ib.current_func,addr:ico_addr,val:ic_new;
        ls_bit64 ic_ret = ls_ir_new_vreg:ib,fid:ib.current_func;
        or (is_pre == 1) {
            ls_ir_emit_mov:ib,fid:ib.current_func,dst:ic_ret,src1:ic_new;
        } or (1) {
            ls_ir_emit_mov:ib,fid:ib.current_func,dst:ic_ret,src1:ic_old;
        };
        return ic_ret;
    };
    ls_bit64 name_ptr = get_ast_name_ptr:p,id:operand_id;
    ls_bit64_size name_len = get_ast_name_len:p,id:operand_id;
    ls_bit64 target = var_lookup:ib,name_ptr:name_ptr,name_len:name_len;
    ls_bit64 is_global = 0;
    ls_bit64 gaddr_v = 0;
    or (target == VAR_NOT_FOUND) {
        // 全局变量：取地址 + LOAD 当前值
        ls_bit64 gid = gvar_lookup:ib,name_ptr:name_ptr,name_len:name_len;
        or (gid == VAR_NOT_FOUND) {
            ib.status = ib.status | IB_ERR_BUILD_LOOKUP;
            return 0 - 1;
        };
        ls_bit64_size sym_len = 7 + name_len;
        ls_bit64 symb = ls_alloc:(sym_len + 1);
        ls_bit64 sl2 = gvar_sym_name:name_ptr,name_len:name_len,out:symb;
        gaddr_v = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_global:ib,fid:ib.current_func,dst:gaddr_v,lbl_ptr:symb,lbl_len:sl2;
        target = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_load:ib,fid:ib.current_func,dst:target,addr:gaddr_v;
        is_global = 1;
    };

    // old_val 留一份（post 返回用；局部变量 target 会被 MOV 原地覆盖，需先拷）
    ls_bit64 oldv = ls_ir_new_vreg:ib,fid:ib.current_func;
    ls_ir_emit_mov:ib,fid:ib.current_func,dst:oldv,src1:target;

    ls_bit64 one = ls_ir_new_vreg:ib,fid:ib.current_func;
    ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:one,imm_val:1;
    ls_bit64 newv = ls_ir_new_vreg:ib,fid:ib.current_func;
    ls_bit64 irop = 5;
    or (is_inc == 0) { irop = 6; };
    ls_ir_emit_binary:ib,fid:ib.current_func,op:irop,dst:newv,src1:oldv,src2:one;

    or (is_global == 1) {
        ls_ir_emit_store:ib,fid:ib.current_func,addr:gaddr_v,val:newv;
    } or (1) {
        ls_ir_emit_mov:ib,fid:ib.current_func,dst:target,src1:newv;
    };

    // 返回值：pre → 新值；post → 旧值
    ls_bit64 retv = ls_ir_new_vreg:ib,fid:ib.current_func;
    or (is_pre == 1) {
        ls_ir_emit_mov:ib,fid:ib.current_func,dst:retv,src1:newv;
    } or (1) {
        ls_ir_emit_mov:ib,fid:ib.current_func,dst:retv,src1:oldv;
    };
    return retv;
}

// 取地址：ADDR v, v_src
ls_bit64_symbol build_addr:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 operand_id = get_ast_child1:p,id:ast_id;
    // &*p ⇔ &p（对齐 C 版：对解引用操作数取其变量槽地址）
    or (operand_id != 0 && (get_ast_kind:p,id:operand_id) == 21) {
        ls_bit64 inner = get_ast_child1:p,id:operand_id;
        or (inner != 0 && (get_ast_kind:p,id:inner) == 26) {
            ls_bit64 iname_ptr = get_ast_name_ptr:p,id:inner;
            ls_bit64_size iname_len = get_ast_name_len:p,id:inner;
            ls_bit64 islot = var_lookup:ib,name_ptr:iname_ptr,name_len:iname_len;
            or (islot == VAR_NOT_FOUND) {
                ib.status = ib.status | IB_ERR_BUILD_LOOKUP;
                return 0 - 1;
            };
            ls_bit64 iaddr = ls_ir_new_vreg:ib,fid:ib.current_func;
            ls_ir_emit_addr:ib,fid:ib.current_func,dst:iaddr,src1:islot;
            return iaddr;
        };
        return build_expr:ib,ast_id:inner;
    };
    // ★ 2026-12-16：&s.field / &(*p).y —— 取字段地址
    or (operand_id != 0 && (get_ast_kind:p,id:operand_id) == 19) {
        return build_member_addr:ib,ast_id:operand_id;
    };
    // 数组元素地址 &arr[i]
    or (operand_id != 0 && (get_ast_kind:p,id:operand_id) == 22) {
        return build_subscript:ib,ast_id:operand_id,addr_only:1;
    };
    // S5.2 简化：只支持 &x（x 是 IDENT）
    or ((get_ast_kind:p,id:operand_id) != 26) {
        ib.status = ib.status | IB_ERR_BUILD_ADDR;
        return 0 - 1;
    };
    ls_bit64 name_ptr = get_ast_name_ptr:p,id:operand_id;
    ls_bit64_size name_len = get_ast_name_len:p,id:operand_id;
    // ★ 2026-12-13（修 BUG：&全局标量）：先查全局——g_ 开头/模块级变量取地址走 GLOBAL 标签。
    ls_bit64 gw0 = gvar_lookup:ib,name_ptr:name_ptr,name_len:name_len;
    or (gw0 != VAR_NOT_FOUND) {
        ls_bit64_size sym_len0 = 7 + name_len;
        ls_bit64 symb0 = ls_alloc:(sym_len0 + 1);
        ls_bit64 sl0 = gvar_sym_name:name_ptr,name_len:name_len,out:symb0;
        ls_bit64 gdst0 = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_global:ib,fid:ib.current_func,dst:gdst0,lbl_ptr:symb0,lbl_len:sl0;
        return gdst0;
    };
    ls_bit64 src = var_lookup:ib,name_ptr:name_ptr,name_len:name_len;
    or (src == VAR_NOT_FOUND) {
        ib.status = ib.status | IB_ERR_BUILD_LOOKUP;
        return 0 - 1;
    };
    // 结构体实体变量：其 vreg 本身就是块首地址，&e 用 MOV 复制该地址（对齐 C 版）
    ls_bit64 sidx = var_lookup_idx:ib,name_ptr:name_ptr,name_len:name_len;
    or (sidx != VAR_NOT_FOUND) {
        ls_bit64 *bss[] = ib.var_struct_sym;
        or (bss[sidx] != 0) {
            ls_bit64 sdst = ls_ir_new_vreg:ib,fid:ib.current_func;
            ls_ir_emit_mov:ib,fid:ib.current_func,dst:sdst,src1:src;
            return sdst;
        };
    };
    ls_bit64 dst = ls_ir_new_vreg:ib,fid:ib.current_func;
    ls_ir_emit_addr:ib,fid:ib.current_func,dst:dst,src1:src;
    return dst;
}

// 解引用：LOAD v, v_src
ls_bit64_symbol build_deref:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 operand_id = get_ast_child1:p,id:ast_id;
    ls_bit64_symbol src = build_expr:ib,ast_id:operand_id;
    or (src < 0) { return 0 - 1; };
    ls_bit64 dst = ls_ir_new_vreg:ib,fid:ib.current_func;
    ls_ir_emit_load:ib,fid:ib.current_func,dst:dst,addr:src;
    return dst;
}

// 前置声明（build_expr 里会调）
ls_bit64_symbol build_member:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
ls_bit64_symbol build_subscript:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id,addr_only:(ls_bit64)addr_only;
ls_bit64_symbol build_subscript_member:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id,addr_only:(ls_bit64)addr_only;

// ★ 2026-12-16：结构体字段数组的元素宽度（供柔性数组/成员数组下标步长与存取宽度用）
ls_bit64 member_elem_width:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    Parser *p2 = ib.p;
    ls_bit64 probe2 = ast_id;
    loop (; ; ; ;) {
        ls_bit64 c1m = get_ast_child1:p2,id:probe2;
        or ((get_ast_kind:p2,id:c1m) == 22) { probe2 = c1m; };
        or ((get_ast_kind:p2,id:c1m) != 22) { loopStop; };
    };
    ls_bit64 ma2 = get_ast_child1:p2,id:probe2;
    or (ma2 == 0 || (get_ast_kind:p2,id:ma2) != 19) { return 8; };
    ls_bit64 mb2 = get_ast_child1:p2,id:ma2;
    or (mb2 == 0) { return 8; };
    ls_bit64 base_p2 = 0;
    ls_bit64 base_l2 = 0;
    ls_bit64 vsym2 = 0;
    or ((get_ast_kind:p2,id:mb2) == 26) {
        base_p2 = get_ast_name_ptr:p2,id:mb2;
        base_l2 = get_ast_name_len:p2,id:mb2;
        ls_bit64 vi2 = var_lookup_idx:ib,name_ptr:base_p2,name_len:base_l2;
        or (vi2 != VAR_NOT_FOUND) {
            ls_bit64 *vss3[] = ib.var_struct_sym;
            or (vss3[vi2] != 0) { vsym2 = vss3[vi2] - 1; };
        } or (1) {
            ls_bit64 gi2 = gvar_lookup:ib,name_ptr:base_p2,name_len:base_l2;
            or (gi2 != VAR_NOT_FOUND) {
                ls_bit64 *gss3[] = ib.gvar_struct_sym;
                or (gss3[gi2] != 0) { vsym2 = gss3[gi2] - 1; };
            };
        };
    };
    or (vsym2 == 0) { return 8; };
    SymTab *st2 = ib.st;
    ls_bit64 fp2 = get_ast_name_ptr:p2,id:ma2;
    ls_bit64_size fl2 = get_ast_name_len:p2,id:ma2;
    ls_bit64 *tnf3[] = st2.sym_n_fields;
    ls_bit64 nf3 = tnf3[vsym2];
    ls_bit64 *sfb3[] = st2.sym_field_base;
    ls_bit64 fb3 = sfb3[vsym2];
    ls_bit64 *fnp3[] = st2.field_name_ptr;
    ls_bit64 *fnl3[] = st2.field_name_len;
    ls_bit64 *ftp3[] = st2.field_type_ptr;
    ls_bit64 *ftl3[] = st2.field_type_len;
    ls_bit64 fw3 = 8;
    ls_bit64 q3 = 0;
    loop (; q3 < nf3 ; q3 = q3 + 1 ;0;) {
        ls_bit64 k3 = fb3 + q3;
        or (fnl3[k3] == fl2) {
            ls_bit64 eq3 = str_eq:fnp3[k3],len:fl2,lit:fp2,lit_len:fl2;
            or (eq3 == 1) {
                ls_bit64 w3 = type_name_width:ftp3[k3],tl:ftl3[k3];
                or (w3 > 0) { fw3 = w3; };
            };
        };
    };
    return fw3;
}


ls_bit64_symbol build_member_impl:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id,want_addr:(ls_bit64)want_addr{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 base_id = get_ast_child1:p,id:ast_id;
    ls_bit64 base_vreg = 0;
    ls_bit64 struct_sym = 0;
    ls_bit64 vidx = VAR_NOT_FOUND;
    ls_bit64 base_is_expr = 0;
    // ★ 2026-12-16（对齐 C 版）：`(*p).x` —— base = 解引用表达式（`*p`），
    //   取 inner 的指针值当块首地址，struct_sym 取 inner 的 var_struct_sym。
    or (base_id != 0 && (get_ast_kind:p,id:base_id) == 21) {
        ls_bit64 inner9 = get_ast_child1:p,id:base_id;
        or (inner9 != 0 && (get_ast_kind:p,id:inner9) == 26) {
            ls_bit64 in_ptr9 = get_ast_name_ptr:p,id:inner9;
            ls_bit64 in_len9 = get_ast_name_len:p,id:inner9;
            ls_bit64 iv9 = var_lookup_idx:ib,name_ptr:in_ptr9,name_len:in_len9;
            or (iv9 != VAR_NOT_FOUND) {
                ls_bit64 *vvr9[] = ib.var_vreg;
                ls_bit64 *vss9[] = ib.var_struct_sym;
                base_vreg = vvr9[iv9];
                or (vss9[iv9] != 0) { struct_sym = vss9[iv9] - 1; };
                base_is_expr = 1;
            };
        };
    };
    // 1. base 不是 IDENT（且不是可解的 (*p).x）
    or (base_is_expr == 0 && (base_id == 0 || (get_ast_kind:p,id:base_id) != 26)) {
        ib.status = ib.status | IB_ERR_BUILD_MEMBER;
        return 0 - 1;
    };
    ls_bit64 base_name_ptr = 0;
    ls_bit64_size base_name_len = 0;
    or (base_is_expr == 0) {
        base_name_ptr = get_ast_name_ptr:p,id:base_id;
        base_name_len = get_ast_name_len:p,id:base_id;
        vidx = var_lookup_idx:ib,name_ptr:base_name_ptr,name_len:base_name_len;
    };

    // 2. var_lookup_idx 失败 → ★ 2026-12-15：回退查模块级变量（gvar）
    //    全局结构体变量：IR_GLOBAL 取块首地址，再 + 字段偏移
    or (base_is_expr == 0 && vidx == VAR_NOT_FOUND) {
        ls_bit64 gid = gvar_lookup:ib,name_ptr:base_name_ptr,name_len:base_name_len;
        or (gid == VAR_NOT_FOUND) {
            ib.status = ib.status | IB_ERR_BUILD_LOOKUP;
            return 0 - 1;
        };
        ls_bit64 *gssp[] = ib.gvar_struct_sym;
        ls_bit64 gss_raw = gssp[gid];
        or (gss_raw == 0) {
            ib.status = ib.status | IB_ERR_BUILD_MEMBER;
            return 0 - 1;
        };
        struct_sym = gss_raw - 1;
        ls_bit64_size gsym_len = 7 + base_name_len;
        ls_bit64 gsymb = ls_alloc:(gsym_len + 1);
        ls_bit64 gsl2 = gvar_sym_name:base_name_ptr,name_len:base_name_len,out:gsymb;
        base_vreg = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_global:ib,fid:ib.current_func,dst:base_vreg,lbl_ptr:gsymb,lbl_len:gsl2;
    };

    // 3. 局部变量：struct_sym_raw == 0 报错（gvar 路径已在上面算好 base_vreg）
    or (base_is_expr == 0 && vidx != VAR_NOT_FOUND) {
        ls_bit64 *vvr[] = ib.var_vreg;
        ls_bit64 *vss[] = ib.var_struct_sym;
        base_vreg = vvr[vidx];
        ls_bit64 struct_sym_raw = vss[vidx];
        or (struct_sym_raw == 0) {
            ib.status = ib.status | IB_ERR_BUILD_MEMBER;
            return 0 - 1;
        };
        struct_sym = struct_sym_raw - 1;
    };




    // 4. 查字段偏移
    SymTab *st = ib.st;
    ls_bit64 fname_ptr = get_ast_name_ptr:p,id:ast_id;
    ls_bit64_size fname_len = get_ast_name_len:p,id:ast_id;
    ls_bit64 offset = 0;
    ls_bit64 found = 0;

    // ★ 2026-12-09 跨模块：优先用预计算字段布局表（s_ast 可能来自别的 Parser，不可用 get_ast_kind）
    ls_bit64 *tnf[] = st.sym_n_fields;
    ls_bit64 n_fields_pre = tnf[struct_sym];
    or (n_fields_pre > 0) {
        ls_bit64 *sfb[] = st.sym_field_base;
        ls_bit64 base = sfb[struct_sym];
        ls_bit64 *fptr[] = st.field_name_ptr;
        ls_bit64 *flen[] = st.field_name_len;
        ls_bit64 *foff[] = st.field_offset;
        ls_bit64 fi = 0;
        loop (; fi < n_fields_pre ; fi = fi + 1 ;0;) {
            ls_bit64 k = base + fi;
            or (flen[k] == fname_len) {
                or ((str_eq:(fptr[k]),len:fname_len,lit:fname_ptr,lit_len:fname_len) == 1) {
                    offset = foff[k];
                    found = 1;
                };
            };
        };
    } or (1) {
        // 回退旧路径：同 Parser 的 struct AST 遍历（无预计算布局时容错）
        ls_bit64 *sn[] = st.sym_node;
        ls_bit64 s_ast = sn[struct_sym];
        or (s_ast != 0 && (get_ast_kind:p,id:s_ast) == 16) {
            ls_bit64 n_fields_lg = ast_child_count:p,id:s_ast;
            ls_bit64 filg = 0;
            loop (; filg < n_fields_lg ; ; ;) {
                ls_bit64 fld = ast_child:p,id:s_ast,i:filg;
                or ((get_ast_kind:p,id:fld) == 4) {
                    ls_bit64 fl_ptr = get_ast_name_ptr:p,id:fld;
                    ls_bit64_size fl_len = get_ast_name_len:p,id:fld;
                    or (fl_len == fname_len && (str_eq:fl_ptr,len:fl_len,lit:fname_ptr,lit_len:fname_len) == 1) {
                        found = 1;
                    };
                    or (found == 0) { offset = offset + 8; };
                };
                filg = filg + 1;
                or (found == 1) { filg = n_fields_lg; };
            };
        };
    };

    // 5. found == 0
    or (found == 0) {
        ib.status = ib.status | IB_ERR_BUILD_MEMBER;
        return 0 - 1;
    };

    // addr = base + offset
    ls_bit64 addr_v = ls_ir_new_vreg:ib,fid:ib.current_func;
    ls_ir_emit_add_imm:ib,fid:ib.current_func,dst:addr_v,src1:base_vreg,imm_val:offset;

    // ★ 2026-12-16: want_addr=1（&s.field 取地址）只返回地址，不 LOAD
    or (want_addr == 1) { return addr_v; };

    // ★ 2026-12-16：字段是数组（含柔性数组 T data[]）→ 数组名退化 = 字段首地址
    ls_bit64 *sn9[] = st.sym_node;
    ls_bit64 s_ast9 = sn9[struct_sym];
    ls_bit64 field_is_arr = 0;
    or (s_ast9 != 0 && (get_ast_kind:p,id:s_ast9) == 16) {
        ls_bit64 nf9 = ast_child_count:p,id:s_ast9;
        ls_bit64 i9 = 0;
        loop (; i9 < nf9 ; i9 = i9 + 1 ;0;) {
            ls_bit64 fld9 = ast_child:p,id:s_ast9,i:i9;
            or ((get_ast_kind:p,id:fld9) == 4) {
                ls_bit64 fp9 = get_ast_name_ptr:p,id:fld9;
                ls_bit64_size fl9 = get_ast_name_len:p,id:fld9;
                or (fl9 == fname_len) {
                    ls_bit64 eq9 = str_eq:fp9,len:fl9,lit:fname_ptr,lit_len:fname_len;
                    or (eq9 == 1) {
                        ls_bit64 ft9 = get_ast_child1:p,id:fld9;
                        or (ft9 != 0 && (ast_get_n_dims:p,id:ft9) > 0) { field_is_arr = 1; };
                    };
                };
            };
        };
    };
    or (field_is_arr == 1) { return addr_v; };

    // dst = LOAD(addr)
    ls_bit64 dst = ls_ir_new_vreg:ib,fid:ib.current_func;
    ls_ir_emit_load:ib,fid:ib.current_func,dst:dst,addr:addr_v;
    return dst;
}

ls_bit64_symbol build_member:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    return build_member_impl:ib,ast_id:ast_id,want_addr:0;
}

// ★ 2026-12-16：`&s.field` / `&(*p).y` 取字段地址
ls_bit64_symbol build_member_addr:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    return build_member_impl:ib,ast_id:ast_id,want_addr:1;
}


// ★ 2026-12-03（数组守护 A-10，对齐 C ir_builder.c:1454 emit_bounds_check）：
//   定长数组 T arr[N] 的每次下标访问，在取地址前插入：
//       if (i >= dim) { ls_print_int_fd(2, i); ls_print_str_fd(2, "\n"); abort:; }
//   静态能判的（字面量/常量）已由 sema 拦下，这里兜变量下标。dim <= 0 跳过。
ls_bit64 emit_bounds_check:(IrBuilder*)ib,idx_v:(ls_bit64)idx_v,dim:(ls_bit64)dim{
    or (idx_v < 0) { return 0; };
    or (dim <= 0) { return 0; };
    ls_bit64 fid = ib.current_func;

    ls_bit64 dim_v = ls_ir_new_vreg:ib,fid:fid;
    ls_ir_emit_mov_imm:ib,fid:fid,dst:dim_v,imm_val:dim;
    ls_bit64 cond = ls_ir_new_vreg:ib,fid:fid;
    ls_ir_emit_binary:ib,fid:fid,op:31,dst:cond,src1:idx_v,src2:dim_v;

    ls_bit64 lab_ok  = ls_ir_new_label:ib,fid:fid;
    ls_bit64 lab_bad = ls_ir_new_label:ib,fid:fid;
    ls_ir_emit_jump_if:ib,fid:fid,cond:cond,label:lab_ok;
    ls_ir_emit_label:ib,fid:fid,label:lab_bad;

    // 越界：打 stderr + 下标值 + 换行，再 abort
    ls_bit64 fd_v = ls_ir_new_vreg:ib,fid:fid;
    ls_ir_emit_mov_imm:ib,fid:fid,dst:fd_v,imm_val:2;
    ls_ir_emit_param:ib,fid:fid,idx_param:0,src:fd_v;
    ls_ir_emit_param:ib,fid:fid,idx_param:1,src:idx_v;
    ls_bit64 _sls6304 = as_lit:"ls_print_int_fd";
    ls_ir_emit_call:ib,fid:fid,dst:(0 - 1),fname_ptr:_sls6304,fname_len:15;

    ls_bit64 nl_v = ls_ir_new_vreg:ib,fid:fid;
    ls_bit64 _sls6307 = as_lit:"\n";
    ls_ir_emit_str:ib,fid:fid,dst:nl_v,str_ptr:_sls6307,str_len:1;
    ls_ir_emit_param:ib,fid:fid,idx_param:0,src:fd_v;
    ls_ir_emit_param:ib,fid:fid,idx_param:1,src:nl_v;
    ls_bit64 one_v = ls_ir_new_vreg:ib,fid:fid;
    ls_ir_emit_mov_imm:ib,fid:fid,dst:one_v,imm_val:1;
    ls_ir_emit_param:ib,fid:fid,idx_param:2,src:one_v;
    ls_bit64 _sls6313 = as_lit:"ls_print_str_fd";
    ls_ir_emit_call:ib,fid:fid,dst:(0 - 1),fname_ptr:_sls6313,fname_len:15;

    ls_bit64 _sls6315 = as_lit:"abort";
    ls_ir_emit_call:ib,fid:fid,dst:(0 - 1),fname_ptr:_sls6315,fname_len:5;
    ls_ir_emit_label:ib,fid:fid,label:lab_ok;
    return 0;
}

// 数组下标：arr[i]（arr 是数组，base 是 AST_IDENT）
// 生成：addr = base + i*8; dst = LOAD(addr)
// 结构体字段数组下标：p.field[i][j]...
// 照 C 版 ir_builder.c 情况 A 翻译
ls_bit64_symbol build_subscript_member:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id,addr_only:(ls_bit64)addr_only{
    Parser *p = ib.p;

    // 收集下标（最外层在前）
    ls_mem *sp = ls_alloc:64;
    ls_bit64 stack[] = sp;
    ls_bit64 cnt = 0;
    ls_bit64 probe = ast_id;
    loop (; ; ; ;) {
        cnt = cnt + 1;
        or (cnt > 8) { ib.status = ib.status | IB_ERR_BUILD_SUBSCRIPT; return 0 - 1; };
        stack[8 - cnt] = get_ast_child2:p,id:probe;
        ls_bit64 c1 = get_ast_child1:p,id:probe;
        or ((get_ast_kind:p,id:c1) == 22) { probe = c1; };
        or ((get_ast_kind:p,id:c1) != 22) { loopStop; };
    };
    ls_bit64 t = 0;
    loop (; t < cnt ; t = t + 1 ;0;) {
        stack[t] = stack[8 - cnt + t];
    };

    // 最内层必须是 MEMBER_ACCESS，且 base 是 IDENT
    ls_bit64 ma = get_ast_child1:p,id:probe;
    or ((get_ast_kind:p,id:ma) != 19) { ib.status = ib.status | IB_ERR_BUILD_MEMBER; return 0 - 1; };
    ls_bit64 ma_base = get_ast_child1:p,id:ma;
    or (ma_base == 0 || (get_ast_kind:p,id:ma_base) != 26) { ib.status = ib.status | IB_ERR_BUILD_MEMBER; return 0 - 1; };

    // 找到结构体变量（★ 2026-12-15：局部查不到 → 回退全局 gvar）
    ls_bit64 base_ptr = get_ast_name_ptr:p,id:ma_base;
    ls_bit64_size base_len = get_ast_name_len:p,id:ma_base;
    ls_bit64 vidx = var_lookup_idx:ib,name_ptr:base_ptr,name_len:base_len;
    ls_bit64 mb_vreg = 0;
    ls_bit64 struct_sym = 0;
    or (vidx == VAR_NOT_FOUND) {
        ls_bit64 gid = gvar_lookup:ib,name_ptr:base_ptr,name_len:base_len;
        or (gid == VAR_NOT_FOUND) { ib.status = ib.status | IB_ERR_BUILD_LOOKUP; return 0 - 1; };
        ls_bit64 *gssp[] = ib.gvar_struct_sym;
        ls_bit64 gss_raw = gssp[gid];
        or (gss_raw == 0) { ib.status = ib.status | IB_ERR_BUILD_MEMBER; return 0 - 1; };
        struct_sym = gss_raw - 1;
        ls_bit64_size gsym_len2 = 7 + base_len;
        ls_bit64 gsymb2 = ls_alloc:(gsym_len2 + 1);
        ls_bit64 gsl3 = gvar_sym_name:base_ptr,name_len:base_len,out:gsymb2;
        mb_vreg = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_global:ib,fid:ib.current_func,dst:mb_vreg,lbl_ptr:gsymb2,lbl_len:gsl3;
    };

    or (vidx != VAR_NOT_FOUND) {
        ls_bit64 *vvr[] = ib.var_vreg;
        ls_bit64 *vss[] = ib.var_struct_sym;
        mb_vreg = vvr[vidx];
        ls_bit64 struct_sym_raw = vss[vidx];
        or (struct_sym_raw == 0) { ib.status = ib.status | IB_ERR_BUILD_MEMBER; return 0 - 1; };
        struct_sym = struct_sym_raw - 1;
    };

    SymTab *st = ib.st;
    ls_bit64 field_ptr = get_ast_name_ptr:p,id:ma;
    ls_bit64_size field_len = get_ast_name_len:p,id:ma;

    // 维度块（8 个 ls_bit64），从 AST 的 array_dims 拷出来
    ls_mem *dp = ls_alloc:64;
    ls_bit64 dims[] = dp;
    ls_bit64 fi = 0;
    loop (; fi < 8 ; fi = fi + 1 ;0;) {
        dims[fi] = 0;
    };

    ls_bit64 offset = 0;
    ls_bit64 found = 0;
    ls_bit64 n_dims = 0;
    // ★ 2026-12-09 跨模块：优先用预计算字段布局表，无表时回退 AST 遍历
    ls_bit64 *tnf2[] = st.sym_n_fields;
    ls_bit64 nf_pre2 = tnf2[struct_sym];
    ls_bit64 *sn[] = st.sym_node;
    ls_bit64 s_ast = sn[struct_sym];
    or (nf_pre2 > 0) {
        ls_bit64 *sfb2[] = st.sym_field_base;
        ls_bit64 fbase2 = sfb2[struct_sym];
        ls_bit64 *fptr2[] = st.field_name_ptr;
        ls_bit64 *flen2[] = st.field_name_len;
        ls_bit64 *foff2[] = st.field_offset;
        fi = 0;
        loop (; fi < nf_pre2 ; fi = fi + 1 ;0;) {
            ls_bit64 k2 = fbase2 + fi;
            or (flen2[k2] == field_len) {
                or ((str_eq:(fptr2[k2]),len:field_len,lit:field_ptr,lit_len:field_len) == 1) {
                    offset = foff2[k2];
                    found = 1;
                };
            };
        };
    };
    // 维度信息：AST 遍历（SymTab 布局表只有 offset，无 dims）
    or (found == 1 && n_dims == 0 && s_ast != 0 && (get_ast_kind:p,id:s_ast) == 16) {
        ls_bit64 n_fields = ast_child_count:p,id:s_ast;
        ls_bit64 fi2 = 0;
        loop (; fi2 < n_fields ; fi2 = fi2 + 1 ;0;) {
            ls_bit64 fld2 = ast_child:p,id:s_ast,i:fi2;
            or ((get_ast_kind:p,id:fld2) == 4) {
                ls_bit64 fl2_ptr = get_ast_name_ptr:p,id:fld2;
                ls_bit64_size fl2_len = get_ast_name_len:p,id:fld2;
                or ((str_eq:fl2_ptr,len:fl2_len,lit:field_ptr,lit_len:field_len) == 1) {
                    ls_bit64 ftype2 = get_ast_child1:p,id:fld2;
                    ls_bit64 ndim2_src = fld2;
                    or (ftype2 != 0) { ndim2_src = ftype2; };
                    n_dims = ast_get_n_dims:p,id:ndim2_src;
                    ls_bit64 d2 = 0;
                    loop (; d2 < n_dims ; ; ;) {
                        dims[d2] = ast_get_array_dim:p,id:ndim2_src,k:d2;
                        d2 = d2 + 1;
                    };
                };
            };
        };
    };
    // AST 回退：预计算表无表（跨模块）或没找到时，走原 AST 遍历（offset + dims）
    or (found == 0) {
        or (s_ast == 0 || (get_ast_kind:p,id:s_ast) != 16) { ib.status = ib.status | IB_ERR_BUILD_MEMBER; return 0 - 1; };
        ls_bit64 n_fields3 = ast_child_count:p,id:s_ast;
        fi = 0;
        loop (; fi < n_fields3 ; fi = fi + 1 ;0;) {
            ls_bit64 fld3 = ast_child:p,id:s_ast,i:fi;
            or ((get_ast_kind:p,id:fld3) == 4) {
                ls_bit64 fl3_ptr = get_ast_name_ptr:p,id:fld3;
                ls_bit64_size fl3_len = get_ast_name_len:p,id:fld3;
                or ((str_eq:fl3_ptr,len:fl3_len,lit:field_ptr,lit_len:field_len) == 1) {
                    found = 1;
                    ls_bit64 ftype3 = get_ast_child1:p,id:fld3;
                    ls_bit64 ndim3_src = fld3;
                    or (ftype3 != 0) { ndim3_src = ftype3; };
                    n_dims = ast_get_n_dims:p,id:ndim3_src;
                    ls_bit64 d3 = 0;
                    loop (; d3 < n_dims ; ; ;) {
                        dims[d3] = ast_get_array_dim:p,id:ndim3_src,k:d3;
                        d3 = d3 + 1;
                    };
                };
                or (found == 0) { offset = offset + 8; };
            };
        };
    };
    or (found == 0) { ib.status = ib.status | IB_ERR_BUILD_MEMBER; return 0 - 1; };
    or (n_dims == 0) { ib.status = ib.status | IB_ERR_BUILD_SUBSCRIPT; return 0 - 1; };
    or (cnt != n_dims) { ib.status = ib.status | IB_ERR_BUILD_SUBSCRIPT; return 0 - 1; };

    // ★ 2026-12-16：字段元素宽度（柔性数组 ls_bit8 data[] 步长 1 等）
    ls_bit64 mem_fw = member_elem_width:ib,ast_id:ast_id;

    // ⚠️ 必须 ls_bit64_symbol：-1 是「未初始化」哨兵，无符号下 < 0 恒假
    ls_bit64_symbol total_off = 0 - 1;
    ls_bit64 k = 0;
    loop (; k < cnt ; k = k + 1 ;0;) {
        ls_bit64_symbol idx_v = build_expr:ib,ast_id:stack[k];
        or (idx_v < 0) { return 0 - 1; };

        ls_bit64 stride = mem_fw;
        ls_bit64 m = k + 1;
        loop (; m < cnt ; ; ;) {
            stride = stride * dims[m];
            m = m + 1;
        };
        ls_bit64 sv = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:sv,imm_val:stride;
        ls_bit64 part = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_binary:ib,fid:ib.current_func,op:7,dst:part,src1:idx_v,src2:sv;
        or (total_off < 0) {
            total_off = part;
        } or (1) {
            ls_bit64 nt = ls_ir_new_vreg:ib,fid:ib.current_func;
            ls_ir_emit_binary:ib,fid:ib.current_func,op:5,dst:nt,src1:total_off,src2:part;
            total_off = nt;
        };
    };
    or (total_off < 0) {
        total_off = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:total_off,imm_val:0;
    };

    ls_bit64 base_addr = ls_ir_new_vreg:ib,fid:ib.current_func;
    ls_ir_emit_add_imm:ib,fid:ib.current_func,dst:base_addr,src1:mb_vreg,imm_val:offset;
    ls_bit64 addr_v = ls_ir_new_vreg:ib,fid:ib.current_func;
    ls_ir_emit_binary:ib,fid:ib.current_func,op:5,dst:addr_v,src1:base_addr,src2:total_off;
    or (addr_only == 1) { return addr_v; };
    ls_bit64 dst = ls_ir_new_vreg:ib,fid:ib.current_func;
    ls_ir_emit_load_width:ib,fid:ib.current_func,dst:dst,addr:addr_v,w:mem_fw;
    return dst;
}

// ★ 2026-12-16（对齐 C 版 flex_implicit_bind）：裸柔性数组首次下标 →
//   未绑定时隐式申领 ls_array_alloc(elem_w × (idx+1))，写回指针槽并标记已绑定。
//   返回新的基址 vreg（已绑定/非柔性数组返回 base_vreg）。
ls_bit64 flex_implicit_bind:(IrBuilder*)ib,vidx:(ls_bit64)vidx,base_vreg:(ls_bit64)base_vreg,idx_v:(ls_bit64)idx_v,elem_w:(ls_bit64)elem_w{
    ls_bit64 *vhh3[] = ib.var_has_header;
    ls_bit64 *vfb3[] = ib.var_flex_bound;
    or (vhh3[vidx] != 1) { return base_vreg; };
    or (vfb3[vidx] != 0) { return base_vreg; };
    ls_bit64 fb_one = ls_ir_new_vreg:ib,fid:ib.current_func;
    ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:fb_one,imm_val:1;
    ls_bit64 fb_cnt = ls_ir_new_vreg:ib,fid:ib.current_func;
    ls_ir_emit_binary:ib,fid:ib.current_func,op:5,dst:fb_cnt,src1:idx_v,src2:fb_one;
    ls_bit64 fb_ew = ls_ir_new_vreg:ib,fid:ib.current_func;
    ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:fb_ew,imm_val:elem_w;
    ls_bit64 fb_bytes = ls_ir_new_vreg:ib,fid:ib.current_func;
    ls_ir_emit_binary:ib,fid:ib.current_func,op:7,dst:fb_bytes,src1:fb_cnt,src2:fb_ew;
    ls_ir_emit_param:ib,fid:ib.current_func,idx_param:0,src:fb_bytes;
    ls_bit64 fb_ptr = ls_ir_new_vreg:ib,fid:ib.current_func;
    ls_bit64 _fbfn = as_lit:"ls_array_alloc";
    ls_ir_emit_call:ib,fid:ib.current_func,dst:fb_ptr,fname_ptr:_fbfn,fname_len:14;
    ls_ir_emit_mov:ib,fid:ib.current_func,dst:base_vreg,src1:fb_ptr;
    vfb3[vidx] = 1;
    return fb_ptr;
}

ls_bit64_symbol build_subscript:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id,addr_only:(ls_bit64)addr_only{
    Parser *p = ib.p;
    ls_bit64 arr_id = get_ast_child1:p,id:ast_id;
    ls_bit64 idx_id = get_ast_child2:p,id:ast_id;
    or (arr_id == 0) {
        ib.status = ib.status | IB_ERR_BUILD_SUBSCRIPT;
        return 0 - 1;
    };
    // 允许：IDENT（数组名）或 MEMBER_ACCESS（结构体字段数组）或嵌套 SUBSCRIPT（多维）
    ls_bit64 arr_kind = get_ast_kind:p,id:arr_id;
    or (arr_kind != 26) {
        or (arr_kind == 19) { return build_subscript_member:ib,ast_id:ast_id,addr_only:0; };
        // 多维数组：剥到最内层 ident 作数组名
        or (arr_kind == 22) {
            ls_bit64 probe2 = arr_id;
            loop (; ; ; ;) {
                ls_bit64 pc1 = get_ast_child1:p,id:probe2;
                or ((get_ast_kind:p,id:pc1) == 22) { probe2 = pc1; };
                or ((get_ast_kind:p,id:pc1) != 22) { loopStop; };
            };
            arr_id = get_ast_child1:p,id:probe2;
            arr_kind = get_ast_kind:p,id:arr_id;
            // 最内层是结构体字段 → 交给 subscript_member（支持多维字段）
            or (arr_kind == 19) { return build_subscript_member:ib,ast_id:ast_id,addr_only:addr_only; };
        };
        or (arr_kind != 26) {
            ib.status = ib.status | IB_ERR_BUILD_SUBSCRIPT;
            return 0 - 1;
        };
    };
    ls_bit64 arr_name_ptr = get_ast_name_ptr:p,id:arr_id;
    ls_bit64_size arr_name_len = get_ast_name_len:p,id:arr_id;

    ls_bit64 vidx = var_lookup_idx:ib,name_ptr:arr_name_ptr,name_len:arr_name_len;
    or (vidx == VAR_NOT_FOUND) {
        // ★ 2026-12-09：模块级全局数组下标（g_gc_off[i] 等）——局部表里没有，
        //   回退查 gvar：拿全局地址 GLOBAL_addr，按 idx*8 取元素。多级下标暂只取一维。
        ls_bit64 gaid = gvar_lookup:ib,name_ptr:arr_name_ptr,name_len:arr_name_len;
        or (gaid != VAR_NOT_FOUND) {
            ls_bit64 *gsl2[] = ib.gvar_sym_len;
            ls_bit64 sym_len2 = gsl2[gaid];
            ls_bit64 symb2 = ls_alloc:(sym_len2 + 1);
            ls_bit64 sl3 = gvar_sym_name:arr_name_ptr,name_len:arr_name_len,out:symb2;
            ls_bit64 gbase = ls_ir_new_vreg:ib,fid:ib.current_func;
            ls_ir_emit_global:ib,fid:ib.current_func,dst:gbase,lbl_ptr:symb2,lbl_len:sl3;
            // 只支持单下标；多维取最外层
            ls_bit64_symbol gidx_v = build_expr:ib,ast_id:idx_id;
            or (gidx_v < 0) { ib.status = ib.status | IB_ERR_BUILD_LOOKUP; return 0 - 1; };
            ls_bit64 ges8 = ls_ir_new_vreg:ib,fid:ib.current_func;
            ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:ges8,imm_val:8;
            ls_bit64 goff_v = ls_ir_new_vreg:ib,fid:ib.current_func;
            ls_ir_emit_binary:ib,fid:ib.current_func,op:7,dst:goff_v,src1:gidx_v,src2:ges8;
            ls_bit64 gaddr_v = ls_ir_new_vreg:ib,fid:ib.current_func;
            ls_ir_emit_binary:ib,fid:ib.current_func,op:5,dst:gaddr_v,src1:gbase,src2:goff_v;
            or (addr_only == 1) { return gaddr_v; };
            ls_bit64 gdst = ls_ir_new_vreg:ib,fid:ib.current_func;
            ls_ir_emit_load:ib,fid:ib.current_func,dst:gdst,addr:gaddr_v;
            return gdst;
        };
        ib.status = ib.status | IB_ERR_BUILD_SUBSCRIPT;
        return 0 - 1;
    };

    ls_bit64 *vvr[] = ib.var_vreg;
    ls_bit64 *vnd[] = ib.var_n_dims;
    ls_bit64 *vds[] = ib.var_dims_start;
    ls_bit64 *vip[] = ib.var_is_pointer;
    ls_bit64 base_vreg = vvr[vidx];
    ls_bit64 n_dims = vnd[vidx];
    ls_bit64 is_ptr_v = vip[vidx];

    // ===== 指针 / 动态数组下标：T *p / T arr[]（n_dims == 0）=====
    // 语义照 C 版「情况 C」：地址 = base + idx * elem_size，元素大小 8
    or (is_ptr_v == 1 && n_dims == 0) {
        // ★ 2026-12-16（对齐 C 版）：指针多级下标 `a[0][1]`（指针数组形参）
        //   逐层收集 index，每层 addr = base + idx * elem_w；
        //   非最后一层：base = 8 字节 load（指针值）；最后一层返回值。
        ls_mem *pmstk_m = ls_alloc:64;
        ls_bit64 pmstk[] = pmstk_m;
        ls_bit64 pmcnt = 0;
        ls_bit64 pmprobe = ast_id;
        loop (; ; ; ;) {
            pmcnt = pmcnt + 1;
            or (pmcnt > 8) { ib.status = ib.status | IB_ERR_BUILD_SUBSCRIPT; return 0 - 1; };
            pmstk[8 - pmcnt] = get_ast_child2:p,id:pmprobe;
            ls_bit64 pmc1 = get_ast_child1:p,id:pmprobe;
            or ((get_ast_kind:p,id:pmc1) == 22) { pmprobe = pmc1; };
            or ((get_ast_kind:p,id:pmc1) != 22) { loopStop; };
        };
        ls_bit64 pt = 0;
        loop (; pt < pmcnt ; pt = pt + 1 ;0;) { pmstk[pt] = pmstk[8 - pmcnt + pt]; };

        ls_bit64 *vew2[] = ib.var_elem_w;
        ls_bit64 _pew = vew2[vidx];
        or (_pew == 0) { _pew = 8; };
        ls_bit64 pmbase = base_vreg;
        // ★ 2026-12-16（对齐 C 版 flex_implicit_bind）：裸柔性数组首次下标 →
        //   未绑定时隐式申领 ls_array_alloc(elem_w × (idx+1))，写回指针槽并标记已绑定
        or (n_dims == 0) {
            ls_bit64_symbol fb_ix = build_expr:ib,ast_id:pmstk[0];
            or (fb_ix >= 0) {
                pmbase = flex_implicit_bind:ib,vidx:vidx,base_vreg:base_vreg,idx_v:fb_ix,elem_w:_pew;
            };
        };
        ls_bit64 pi = 0;
        loop (; pi < pmcnt ; pi = pi + 1 ;0;) {
            ls_bit64_symbol idx_v = build_expr:ib,ast_id:pmstk[pi];
            or (idx_v < 0) { ib.status = ib.status | IB_ERR_BUILD_LOOKUP; return 0 - 1; };
            ls_bit64 es8 = ls_ir_new_vreg:ib,fid:ib.current_func;
            ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:es8,imm_val:_pew;
            ls_bit64 off_v = ls_ir_new_vreg:ib,fid:ib.current_func;
            ls_ir_emit_binary:ib,fid:ib.current_func,op:7,dst:off_v,src1:idx_v,src2:es8;
            ls_bit64 addr_v = ls_ir_new_vreg:ib,fid:ib.current_func;
            ls_ir_emit_binary:ib,fid:ib.current_func,op:5,dst:addr_v,src1:pmbase,src2:off_v;
            or (pi + 1 < pmcnt) {
                // 中间层：取指针值（8 字节 load）作为下一层 base（`a[0][1]` 的 a[0] 是 pa[0] 指针值）
                ls_bit64 pn = ls_ir_new_vreg:ib,fid:ib.current_func;
                ls_ir_emit_load:ib,fid:ib.current_func,dst:pn,addr:addr_v;
                pmbase = pn;
            } or (1) {
                or (addr_only == 1) { return addr_v; };
                ls_bit64 dst_p = ls_ir_new_vreg:ib,fid:ib.current_func;
                ls_ir_emit_load_width:ib,fid:ib.current_func,dst:dst_p,addr:addr_v,w:_pew;
                return dst_p;
            };
        };
        ib.status = ib.status | IB_ERR_BUILD_SUBSCRIPT;
        return 0 - 1;
    };

    or (n_dims == 0) {
        ib.status = ib.status | IB_ERR_BUILD_SUBSCRIPT;
        return 0 - 1;
    };

    // 收集下标：SUB(SUB(m,1),2) 结构，最外层在最外面。
    // stack[0] = 最外层下标（m[1]），与 C 版 indices[0] 对应。
    ls_mem *sp = ls_alloc:64;
    ls_bit64 stack[] = sp;
    ls_bit64 cnt = 0;
    ls_bit64 probe = ast_id;
    loop (; ; ; ;) {
        // stack 从高到低填，最后整体是「由外到内」
        cnt = cnt + 1;
        or (cnt > 8) { ib.status = ib.status | IB_ERR_BUILD_SUBSCRIPT; return 0 - 1; };
        stack[8 - cnt] = get_ast_child2:p,id:probe;
        ls_bit64 c1 = get_ast_child1:p,id:probe;
        or ((get_ast_kind:p,id:c1) == 22) { probe = c1; };
        or ((get_ast_kind:p,id:c1) != 22) { loopStop; };
    };
    // stack 里有效元素从 index 8-cnt 开始，挪到前面
    ls_bit64 t = 0;
    loop (; t < cnt ; t = t + 1 ;0;) {
        stack[t] = stack[8 - cnt + t];
    };

    or (cnt != n_dims) {
        ib.status = ib.status | IB_ERR_BUILD_SUBSCRIPT;
        return 0 - 1;
    };

    // 逐个维度累加偏移：stride = 8 * prod(dims[k+1..n_dims-1])
    // stack[0] 是最外层下标（m[1]），与 C 版 indices[0] 一致
    // ⚠️ 必须 ls_bit64_symbol：-1 是「未初始化」哨兵，无符号下 < 0 恒假
    ls_bit64_symbol total_off = 0 - 1;
    ls_bit64 *vew3[] = ib.var_elem_w;
    ls_bit64 _aew3 = vew3[vidx];
    or (_aew3 == 0) { _aew3 = 8; };
    ls_bit64 k = 0;
    loop (; k < cnt ; k = k + 1 ;0;) {
        ls_bit64_symbol idx_vd6983 = build_expr:ib,ast_id:stack[k];
        or (idx_vd6983 < 0) { return 0 - 1; };

        ls_bit64 stride = _aew3;
        ls_bit64 m = k + 1;
        loop (; m < cnt ; ; ;) {
            // 注意：不能写 vds[vidx][m]（自举下 imul(0,..) 退化），也不能靠
            // ast_load_at —— 这里直接用形参接块地址再下标，最稳。
            ls_bit64 blk = vds[vidx];
            ls_bit64 *ba[] = blk;
            stride = stride * ba[m];
            m = m + 1;
        };

        // ★ A-10 运行期越界检查：dim = 当前维大小 dims[k]
        //   写路径（addr_only==1）不插检查（对齐 C：写走 build_ptr_chain_addr 无 bounds）
        ls_bit64 bk0 = vds[vidx];
        ls_bit64 *ba0[] = bk0;
        or (addr_only == 0) { emit_bounds_check:ib,idx_v:idx_vd6983,dim:ba0[k]; };

        ls_bit64 stride_v = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:stride_v,imm_val:stride;
        ls_bit64 part = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_binary:ib,fid:ib.current_func,op:7,dst:part,src1:idx_vd6983,src2:stride_v;

        or (total_off < 0) {
            total_off = part;
        } or (1) {
            ls_bit64 nt = ls_ir_new_vreg:ib,fid:ib.current_func;
            ls_ir_emit_binary:ib,fid:ib.current_func,op:5,dst:nt,src1:total_off,src2:part;
            total_off = nt;
        };
    };

    or (total_off < 0) {
        total_off = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:total_off,imm_val:0;
    };

    ls_bit64 addr_vd7022 = ls_ir_new_vreg:ib,fid:ib.current_func;
    ls_ir_emit_binary:ib,fid:ib.current_func,op:5,dst:addr_vd7022,src1:base_vreg,src2:total_off;

    or (addr_only == 1) { return addr_vd7022; };
    // dst = LOAD(addr)
    ls_bit64 dst = ls_ir_new_vreg:ib,fid:ib.current_func;
    ls_ir_emit_load_width:ib,fid:ib.current_func,dst:dst,addr:addr_vd7022,w:_aew3;
    // ★ 2026-12-13（修 float 数组元素 read-back）：元素是浮点 → 标 vreg_is_float
    ls_bit64 *vefr[] = ib.var_elem_float;
    or (vefr[vidx] == 1) { vreg_set_float:ib,fid:ib.current_func,vreg:dst; };
    return dst;
}


// ============================================================
// 显式强转 (T)expr —— 对齐 C 的 (int64_t)x
//
// 语义（与 C 一致）：
//   同位宽  → 按位重解释，只改 unsigned 标记
//   宽→窄   → 截断（movzbq/movzwq/movl 或 movsbq/movswq/movslq）
//   窄→宽   → 零扩展（无符号）或符号扩展（有符号）
// ============================================================
ls_bit64_symbol build_cast:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 operand = get_ast_child1:p,id:ast_id;
    ls_bit64_symbol src = build_expr:ib,ast_id:operand;
    or (src < 0) { return 0 - 1; };

    ls_bit64 tptr = get_ast_name_ptr:p,id:ast_id;
    ls_bit64 tlen = get_ast_name_len:p,id:ast_id;
    ls_bit64 is_ptr = get_ast_int:p,id:ast_id;

    ls_bit64 dst = ls_ir_new_vreg:ib,fid:ib.current_func;
    ls_ir_emit_mov:ib,fid:ib.current_func,dst:dst,src1:src;

    ls_bit64 width = 8;
    or (is_ptr == 0) { width = type_name_width:tptr,tl:tlen; };
    // DEBUG-OFF: ls_emit_print_str("[CAST] tlen="); ls_print_int(tlen);
    // DEBUG-OFF: ls_emit_print_str(" width="); ls_print_int(width);
    // DEBUG-OFF: ls_emit_print_str(" isptr="); ls_print_int(is_ptr);
    // DEBUG-OFF: ls_print_ln:;

    ls_bit64 tgt_un = type_name_is_unsigned:tptr,tl:tlen;

    // ★ 2026-12-13（修 BUG-2 浮点强转）：源/目标只要有一边是浮点，就不能按位搬运。
    //   修复前 (ls_bit64)1.666 直接 mov，拿到的是 double 位模式，不是 1。
    //   —— 对齐 C 版 ir_builder.c build_cast 的浮点分支。
    ls_bit64 _flt = as_lit:"ls_bit1_bit8_bit23";
    ls_bit64 _flt2 = as_lit:"ls_bit1_bit11_bit52";
    ls_bit64 _flt3 = as_lit:"ls_bit64_bit64";
    ls_bit64 tgt_is_float = 0;
    or ((str_eq:tptr,len:tlen,lit:_flt,lit_len:18) == 1) { tgt_is_float = 1; };
    or ((str_eq:tptr,len:tlen,lit:_flt2,lit_len:19) == 1) { tgt_is_float = 1; };
    or ((str_eq:tptr,len:tlen,lit:_flt3,lit_len:14) == 1) { tgt_is_float = 1; };
    ls_bit64 src_is_float = vreg_get_float:ib,fid:ib.current_func,vreg:src;

    // 浮点 → 整数：F2I（cvttsd2si 截断，对齐 C 的 (int)3.9 == 3）
    or (src_is_float == 1 && tgt_is_float == 0) {
        ls_ir_emit_float_to_int:ib,fid:ib.current_func,dst:dst,src1:src;
        or (tgt_un == 1) {
            vreg_set_unsigned:ib,fid:ib.current_func,vreg:dst,v:1;
        };
        return dst;
    };
    // 整数 → 浮点：I2F（cvtsi2sd）
    or (src_is_float == 0 && tgt_is_float == 1) {
        ls_ir_emit_unary:ib,fid:ib.current_func,op:48,dst:dst,src1:src;
        vreg_set_float:ib,fid:ib.current_func,vreg:dst;
        return dst;
    };
    // 浮点 → 浮点：按位搬运 + 标记浮点
    or (src_is_float == 1 && tgt_is_float == 1) {
        vreg_set_float:ib,fid:ib.current_func,vreg:dst;
        return dst;
    };

    // 窄类型：截断/扩展
    or (width > 0 && width < 8) {
        ls_bit64 is_signed = 1;
        or (tgt_un == 1) { is_signed = 0; };
        ls_ir_emit_trunc:ib,fid:ib.current_func,dst:dst,src1:dst,width:width,is_signed:is_signed;
    };

    return dst;
}

// ============================================================
// sizeof(T) —— 2026-11-17 新增，与 C 侧 / 生产侧一致
// 只支持 sizeof(类型)；解析期产 AST_SIZE_OF，这里算成常量立即数。
// ============================================================

ls_bit64 type_sizeof_ls:(IrBuilder*)ib,type_node:(ls_bit64)type_node,depth_guard:(ls_bit64)depth_guard;

// 结构体大小：字段求和（与 struct 偏移算法一致：每字段 8 字节对齐）
ls_bit64 sizeof_struct:(IrBuilder*)ib,struct_sym:(ls_bit64)struct_sym,depth_guard:(ls_bit64)depth_guard{
    or (depth_guard > 16) { return 0; };
    SymTab *st = ib.st;
    or (st == 0) { return 0; };
    // ★ 2026-12-16（对齐 C 版 Symbol.struct_size）：sema 算好的字段偏移+对齐总大小
    ls_bit64 *ssz_arr[] = st.sym_struct_size;
    ls_bit64 ssz_pre = ssz_arr[struct_sym];
    or (ssz_pre > 0) { return ssz_pre; };
    // ★ 2026-12-09 跨模块：优先用预计算字段数（s_ast AST id 可能来自别的 Parser）
    ls_bit64 *tnf[] = st.sym_n_fields;
    ls_bit64 nf_pre = tnf[struct_sym];
    or (nf_pre > 0) {
        ls_bit64 totalp = nf_pre * 8;
        or (totalp == 0) { totalp = 8; };
        return totalp;
    };
    ls_bit64 *sn[] = st.sym_node;
    ls_bit64 s_ast = sn[struct_sym];
    or (s_ast == 0) { return 0; };
    Parser *p = ib.p;
    or ((get_ast_kind:p,id:s_ast) != 16) { return 0; };
    ls_bit64 n_fields = ast_child_count:p,id:s_ast;
    ls_bit64 total = 0;
    ls_bit64 fi = 0;
    loop (; fi < n_fields ; fi = fi + 1 ;0;) {
        ls_bit64 fld = ast_child:p,id:s_ast,i:fi;
        or ((get_ast_kind:p,id:fld) == 4) {
            total = total + 8;
        };
    };
    or (total == 0) { total = 8; };
    return total;
}

// ★ 2026-12-15：枚举宽度（对齐 C 版 ls_enum_width_of_node）
//   ① 显式底层类型（bitSort ls_bit32 E{...}，child1=AST_TYPE）→ 该类型宽度
//   ② 老写法 → 按成员取值算所需位宽（负数留有符号位）
ls_bit64 enum_width_of_node:(Parser*)p,node:(ls_bit64)node{
    or (node == 0) { return 8; };
    or ((get_ast_kind:p,id:node) != 17) { return 8; };
    // ① 显式底层类型
    ls_bit64 bt = get_ast_child1:p,id:node;
    or (bt != 0 && (get_ast_kind:p,id:bt) == 29) {
        ls_bit64 bn = get_ast_name_ptr:p,id:bt;
        ls_bit64 bl = get_ast_name_len:p,id:bt;
        ls_bit64 bw = type_name_width:bn,tl:bl;
        or (bw > 0) { return bw; };
    };
    // ② 按成员取值定宽度
    ls_bit64 nv = ast_child_count:p,id:node;
    ls_bit64 need_u = 0;
    ls_bit64 need_s = 0;
    ls_bit64 i = 0;
    loop (; i < nv ; i = i + 1 ;0;) {
        ls_bit64 m = ast_child:p,id:node,i:i;
        or ((get_ast_kind:p,id:m) == 26) {
            ls_bit64_symbol v = get_ast_int:p,id:m;
            or (v < 0) {
                // 负数：mag = -(v+1)，b 使 mag < 2^(b-1)
                ls_bit64 mag = 0 - (v + 1);
                ls_bit64 b = 1;
                loop (; b < 64 ; ; ;) {
                    ls_bit64 p2 = 1;
                    ls_bit64 t = 0;
                    loop (; t < b - 1 ; t = t + 1 ;0;) { p2 = p2 * 2; };
                    or (mag < p2) { loopStop; };
                    b = b + 1;
                };
                or (b > need_s) { need_s = b; };
            } or (1) {
                ls_bit64 b2 = 1;
                loop (; b2 < 64 ; ; ;) {
                    ls_bit64 p2b = 1;
                    ls_bit64 t2 = 0;
                    loop (; t2 < b2 ; t2 = t2 + 1 ;0;) { p2b = p2b * 2; };
                    or (v < p2b) { loopStop; };
                    b2 = b2 + 1;
                };
                or (b2 > need_u) { need_u = b2; };
            };
        };
    };
    ls_bit64 bits = need_u;
    or (need_s > 0) {
        ls_bit64 sb = need_s + 1;
        or (sb > bits) { bits = sb; };
    };
    or (bits <= 8) { return 1; };
    or (bits <= 16) { return 2; };
    or (bits <= 32) { return 4; };
    return 8;
}

// ★ 2026-12-16：按「类型名」求宽度（sizeByte(g.e) / sizeByte(arr[0]) 用）
ls_bit64 sizeof_name_width:(IrBuilder*)ib,nm:(ls_bit64)nm,nl:(ls_bit64)nl,depth_guard:(ls_bit64)depth_guard{
    or (depth_guard > 16) { return 0; };
    ls_bit64 w = type_name_width:nm,tl:nl;
    or (w > 0) { return w; };
    Parser *p = ib.p;
    ls_bit64 _f1 = as_lit:"ls_bit1_bit8_bit23";
    or ((str_eq:nm,len:nl,lit:_f1,lit_len:18) == 1) { return 2; };
    ls_bit64 _f2 = as_lit:"ls_bit1_bit11_bit52";
    or ((str_eq:nm,len:nl,lit:_f2,lit_len:19) == 1) { return 4; };
    ls_bit64 _f3 = as_lit:"ls_bit64_bit64";
    or ((str_eq:nm,len:nl,lit:_f3,lit_len:14) == 1) { return 8; };
    ls_bit64 _stv = ib.st;
    or (_stv != 0) {
        SymTab *st = ib.st;
        ls_bit64_symbol sj = symtab_lookup_global:st,name_ptr:nm,name_len:nl;
        or (sj < st.n_syms) {
            ls_bit64 *sk[] = st.sym_kind;
            or (sk[sj] == 4) {
                ls_bit64 *sn[] = st.sym_node;
                ls_bit64 snode = sn[sj];
                or (snode != 0) {
                    ls_bit64 snk = get_ast_kind:p,id:snode;
                    or (snk == 16) {
                        return sizeof_struct:ib,struct_sym:sj,depth_guard:(depth_guard + 1);
                    };
                    or (snk == 17) {
                        return enum_width_of_node:p,node:snode;
                    };
                    or (snk == 18) {
                        ls_bit64 base = get_ast_child1:p,id:snode;
                        return type_sizeof_ls:ib,type_node:base,depth_guard:(depth_guard + 1);
                    };
                };
            };
        };
    };
    return 0;
}

ls_bit64 type_sizeof_ls:(IrBuilder*)ib,type_node:(ls_bit64)type_node,depth_guard:(ls_bit64)depth_guard{
    or (depth_guard > 16) { return 0; };
    or (type_node == 0) { return 0; };
    Parser *p = ib.p;
    ls_bit64 tkind_sz = get_ast_kind:p,id:type_node;
    // ★ 2026-12-16：sizeByte(变量名) 走表达式分支（AST_IDENT），也按 same name 处理
    or (tkind_sz != 29 && tkind_sz != 26) { return 0; };

    // 1. 指针：一律 8
    ls_bit64 flags = 0;
    or (tkind_sz == 29) { flags = get_ast_flags:p,id:type_node; };
    ls_bit64 ptr_depth = flags & 15;
    or (ptr_depth > 0) { return 8; };

    // 2. 动态数组：编译期不知道
    ls_bit64 array_size = ast_get_array_size:p,id:type_node;
    or (array_size == 0 - 1) { return 0; };

    // 3. 元素大小
    ls_bit64 nm = get_ast_name_ptr:p,id:type_node;
    ls_bit64 nl = get_ast_name_len:p,id:type_node;
    ls_bit64 elem = type_name_width:nm,tl:nl;

    // 3a. void
    ls_bit64 _lt = as_lit:"ls_void";
    or (elem == 0 && (str_eq:nm,len:nl,lit:_lt,lit_len:7) == 1) { return 0; };
    ls_bit64 _lt2 = as_lit:"void";
    or (elem == 0 && (str_eq:nm,len:nl,lit:_lt2,lit_len:4) == 1) { return 0; };

    // 3b. 浮点
    ls_bit64 _lt3 = as_lit:"ls_bit1_bit8_bit23";
    or (elem == 0 && (str_eq:nm,len:nl,lit:_lt3,lit_len:18) == 1){ elem = 2; };
    ls_bit64 _lt4 = as_lit:"ls_bit1_bit11_bit52";
    or (elem == 0 && (str_eq:nm,len:nl,lit:_lt4,lit_len:19) == 1){ elem = 4; };
    ls_bit64 _lt5 = as_lit:"ls_bit64_bit64";
    or (elem == 0 && (str_eq:nm,len:nl,lit:_lt5,lit_len:14) == 1)    { elem = 8; };

    // 3c. 结构体 / 类型别名
    ls_bit64 _stv = ib.st;
    or (elem == 0 && _stv != 0) {
        SymTab *st = ib.st;
        ls_bit64_symbol sj = symtab_lookup_global:st,name_ptr:nm,name_len:nl;
        or (sj < st.n_syms) {
            ls_bit64 *sk[] = st.sym_kind;
            or (sk[sj] == 4) {
                ls_bit64 *sn2[] = st.sym_node;
                ls_bit64 snode = sn2[sj];
                or (snode != 0) {
                    ls_bit64 snk = get_ast_kind:p,id:snode;
                    or (snk == 16) {
                        elem = sizeof_struct:ib,struct_sym:sj,depth_guard:(depth_guard + 1);
                    };
                    or (snk == 18) {
                        ls_bit64 base = get_ast_child1:p,id:snode;
                        elem = type_sizeof_ls:ib,type_node:base,depth_guard:(depth_guard + 1);
                    };
                    or (snk == 17) {
                        elem = enum_width_of_node:p,node:snode;
                    };
                };
            };
        };
    };

    // ★ 2026-12-16（对齐 C 版 sizeof_expr_node「普通变量名」分支）：
    //   sizeByte(a) 里 a 是变量不是类型 —— 查 IR var_map 拿变量类型名，再按类型名求宽度
    or (elem == 0) {
        ls_bit64 vix = var_lookup_idx:ib,name_ptr:nm,name_len:nl;
        or (vix != VAR_NOT_FOUND) {
            ls_bit64 *vtpv[] = ib.var_type_ptr;
            ls_bit64 *vtlv[] = ib.var_type_len;
            ls_bit64 vtn = vtpv[vix];
            ls_bit64 vtl = vtlv[vix];
            or (vtn != 0 && vtl > 0) {
                // 先按基本类型宽度
                elem = type_name_width:vtn,tl:vtl;
                // 再按 SymTab 的 TYPE 符号（struct / 枚举 / 指针）
                or (elem == 0 && _stv != 0) {
                    SymTab *st6 = ib.st;
                    ls_bit64_symbol sj6 = symtab_lookup_global:st6,name_ptr:vtn,name_len:vtl;
                    or (sj6 < st6.n_syms) {
                        ls_bit64 *sk6[] = st6.sym_kind;
                        or (sk6[sj6] == 4) {
                            ls_bit64 *sn6[] = st6.sym_node;
                            ls_bit64 snode6 = sn6[sj6];
                            or (snode6 != 0) {
                                ls_bit64 snk6 = get_ast_kind:p,id:snode6;
                                or (snk6 == 16) {
                                    elem = sizeof_struct:ib,struct_sym:sj6,depth_guard:(depth_guard + 1);
                                };
                                or (snk6 == 17) {
                                    elem = enum_width_of_node:p,node:snode6;
                                };
                            };
                        };
                    };
                };
            };
        };
    };

    or (elem == 0) { return 0; };

    // 4. 数组乘上去
    or (array_size > 0) { return elem * array_size; };
    // ★ 2026-12-16：普通变量名分支（已在 var_map 找到）→ 乘上维度乘积（对齐 C sizeof_var_binding）
    or (array_size == 0) {
        ls_bit64 vix2 = var_lookup_idx:ib,name_ptr:nm,name_len:nl;
        or (vix2 != VAR_NOT_FOUND) {
            ls_bit64 *vnd2[] = ib.var_n_dims;
            ls_bit64 nd2 = vnd2[vix2];
            or (nd2 > 0) {
                ls_bit64 *vds2arr[] = ib.var_dims_start;
                ls_bit64 dblk2 = vds2arr[vix2];
                or (dblk2 != 0) {
                    ls_bit64 *da2[] = dblk2;
                    ls_bit64 prod2 = 1;
                    ls_bit64 di2 = 0;
                    loop (; di2 < nd2 ; di2 = di2 + 1 ;0;) { prod2 = prod2 * da2[di2]; };
                    return elem * prod2;
                };
            };
        };
    };
    return elem;
}

// ★ 2026-12-16（数组元素宽度对齐 C 版 elem_cell_width）：
//   「单个元素」的字节宽度（不乘维度）。指针/未知 → 8。
//   对齐 C 版 ir_builder.c:3560 elem_cell_width。
ls_bit64 elem_cell_width:(IrBuilder*)ib,type_node:(ls_bit64)type_node{
    or (type_node == 0) { return 8; };
    Parser *p = ib.p;
    or ((get_ast_kind:p,id:type_node) != 29) { return 8; };
    ls_bit64 flags = get_ast_flags:p,id:type_node;
    ls_bit64 pd = flags & AST_FLAG_TYPE_PTR_DEPTH_MASK;
    or (pd > 0) { return 8; };
    ls_bit64 nm = get_ast_name_ptr:p,id:type_node;
    ls_bit64 nl = get_ast_name_len:p,id:type_node;
    ls_bit64 w = type_name_width:nm,tl:nl;
    or (w > 0) { return w; };
    ls_bit64 _f1 = as_lit:"ls_bit1_bit8_bit23";
    or ((str_eq:nm,len:nl,lit:_f1,lit_len:18) == 1) { return 4; };
    ls_bit64 _f2 = as_lit:"ls_bit1_bit11_bit52";
    or ((str_eq:nm,len:nl,lit:_f2,lit_len:19) == 1) { return 8; };
    ls_bit64 _f3 = as_lit:"ls_bit64_bit64";
    or ((str_eq:nm,len:nl,lit:_f3,lit_len:14) == 1) { return 8; };
    ls_bit64 _stv = ib.st;
    or (_stv != 0) {
        SymTab *st = ib.st;
        ls_bit64_symbol sj = symtab_lookup_global:st,name_ptr:nm,name_len:nl;
        or (sj < st.n_syms) {
            ls_bit64 *sk[] = st.sym_kind;
            or (sk[sj] == 4) {
                ls_bit64 *sn[] = st.sym_node;
                ls_bit64 snode = sn[sj];
                or (snode != 0) {
                    ls_bit64 snk = get_ast_kind:p,id:snode;
                    or (snk == 16) {
                        ls_bit64 ssz = sizeof_struct:ib,struct_sym:sj,depth_guard:1;
                        or (ssz > 0) { return ssz; };
                    };
                    or (snk == 17) { return enum_width_of_node:p,node:snode; };
                    or (snk == 18) {
                        ls_bit64 base = get_ast_child1:p,id:snode;
                        return elem_cell_width:ib,type_node:base;
                    };
                };
            };
        };
    };
    return 8;
}

ls_bit64_symbol build_sizeof:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 ttype = get_ast_child1:p,id:ast_id;
    ls_bit64 sz = 0;
    ls_bit64 tsk = 0;
    or (ttype != 0) { tsk = get_ast_kind:p,id:ttype; };

    // ★ 2026-12-16（对齐 C 版 build_sizeof 数组 header）：sizeByte(柔性数组变量) 走运行期读 header
    or (tsk == 26) {
        ls_bit64 hsz_np = get_ast_name_ptr:p,id:ttype;
        ls_bit64 hsz_nl = get_ast_name_len:p,id:ttype;
        ls_bit64 hsz_vi = var_lookup_idx:ib,name_ptr:hsz_np,name_len:hsz_nl;
        or (hsz_vi != VAR_NOT_FOUND) {
            ls_bit64 *hhv[] = ib.var_has_header;
            ls_bit64 *vabv[] = ib.var_alloc_bytes;
            or (vabv[hsz_vi] > 0) {
                sz = vabv[hsz_vi];
            }
            or (sz == 0 && hhv[hsz_vi] == 1) {
                ls_bit64 *vvr9[] = ib.var_vreg;
                ls_ir_emit_param:ib,fid:ib.current_func,idx_param:0,src:vvr9[hsz_vi];
                ls_bit64 hsz_dst = ls_ir_new_vreg:ib,fid:ib.current_func;
                ls_bit64 _abfn = as_lit:"ls_array_bytes";
                ls_ir_emit_call:ib,fid:ib.current_func,dst:hsz_dst,fname_ptr:_abfn,fname_len:14;
                return hsz_dst;
            };
        };
    };

    // ★ 2026-12-16：sizeByte(g.e) —— 结构体字段宽度（查 SymTab field 表）
    or (tsk == 19) {
        ls_bit64 mb = get_ast_child1:p,id:ttype;
        ls_bit64 m_sym = 0;
        or (mb != 0 && (get_ast_kind:p,id:mb) == 26) {
            ls_bit64 mv_np = get_ast_name_ptr:p,id:mb;
            ls_bit64 mv_nl = get_ast_name_len:p,id:mb;
            ls_bit64 mv_idx = var_lookup_idx:ib,name_ptr:mv_np,name_len:mv_nl;
            or (mv_idx != VAR_NOT_FOUND) {
                ls_bit64 *mvss[] = ib.var_struct_sym;
                or (mvss[mv_idx] != 0) { m_sym = mvss[mv_idx] - 1; };
            };
        };
        or (m_sym > 0) {
            SymTab *mst = ib.st;
            ls_bit64 mfn_p = get_ast_name_ptr:p,id:ttype;
            ls_bit64 mfn_l = get_ast_name_len:p,id:ttype;
            ls_bit64 *mf_base_arr[] = mst.sym_field_base;
            ls_bit64 mfb = mf_base_arr[m_sym];
            ls_bit64 *mf_n_arr[] = mst.sym_n_fields;
            ls_bit64 mfn = mf_n_arr[m_sym];
            ls_bit64 *mf_fp[] = mst.field_name_ptr;
            ls_bit64 *mf_fl[] = mst.field_name_len;
            ls_bit64 *mf_tp[] = mst.field_type_ptr;
            ls_bit64 *mf_tl[] = mst.field_type_len;
            ls_bit64 mfi = 0;
            loop (; mfi < mfn ; mfi = mfi + 1 ;0;) {
                ls_bit64 mk = mfb + mfi;
                or (mf_fl[mk] == mfn_l) {
                    or ((str_eq:(mf_fp[mk]),len:mfn_l,lit:mfn_p,lit_len:mfn_l) == 1) {
                        sz = sizeof_name_width:ib,nm:(mf_tp[mk]),nl:(mf_tl[mk]),depth_guard:0;
                    };
                };
            };
        };
    };

    // ★ 2026-12-16：sizeByte(arr[0]) —— 数组元素宽度（取基变量的类型名宽度）
    or (tsk == 22) {
        ls_bit64 sb = get_ast_child1:p,id:ttype;
        loop (; sb != 0 && (get_ast_kind:p,id:sb) == 22 ; ; ;) {
            sb = get_ast_child1:p,id:sb;
        };
        or (sb != 0 && (get_ast_kind:p,id:sb) == 26) {
            ls_bit64 sv_np = get_ast_name_ptr:p,id:sb;
            ls_bit64 sv_nl = get_ast_name_len:p,id:sb;
            ls_bit64 sv_idx = var_lookup_idx:ib,name_ptr:sv_np,name_len:sv_nl;
            or (sv_idx != VAR_NOT_FOUND) {
                ls_bit64 *svtp[] = ib.var_type_ptr;
                ls_bit64 *svtl[] = ib.var_type_len;
                or (svtp[sv_idx] != 0 && svtl[sv_idx] > 0) {
                    sz = sizeof_name_width:ib,nm:(svtp[sv_idx]),nl:(svtl[sv_idx]),depth_guard:0;
                };
            };
        };
    };

    or (sz == 0) { sz = type_sizeof_ls:ib,type_node:ttype,depth_guard:0; };
    or (sz == 0) {
        ib.status = ib.status | IB_ERR_BUILD_STMT;
        return 0 - 1;
    };
    ls_bit64 v = ls_ir_new_vreg:ib,fid:ib.current_func;
    ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:v,imm_val:sz;
    return v;
}


// 表达式分发
ls_bit64_symbol build_expr:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *p = ib.p;
    or (ast_id >= p.ast_count) { return 0 - 1; };
    ls_bit64 kind = get_ast_kind:p,id:ast_id;

    or (kind == 27)   { return build_int_lit:ib,ast_id:ast_id; }
    or (kind == 26)     { return build_ident:ib,ast_id:ast_id; }
    or (kind == 28) { return build_float_lit:ib,ast_id:ast_id; }
    or (kind == 30){ return build_string_lit:ib,ast_id:ast_id; }
    or (kind == 23)    { return build_binary:ib,ast_id:ast_id; }
    or (kind == 24) {
        ls_bit64 _uop = get_ast_op:p,id:ast_id;
        or (_uop == 33 || _uop == 34 || _uop == 35 || _uop == 36) {
            return build_incdec:ib,ast_id:ast_id;
        };
        return build_unary:ib,ast_id:ast_id;
    }
    or (kind == 33)      { return build_cast:ib,ast_id:ast_id; }
    or (kind == 37)   { return build_sizeof:ib,ast_id:ast_id; }
    or (kind == 20)      { return build_addr:ib,ast_id:ast_id; }
    or (kind == 21)     { return build_deref:ib,ast_id:ast_id; }
    or (kind == 19)  { return build_member:ib,ast_id:ast_id; }
    or (kind == 22){ return build_subscript:ib,ast_id:ast_id,addr_only:0; }
    or (kind == 25) { return build_call:ib,ast_id:ast_id; };
    /* ★ 2026-12-20（立项 §4.1 走 A）：JSON 对象字面量 { "k": v } —— 先落成字符串常量（JSON 文本） */
    or (kind == 41) { return build_json_obj:ib,ast_id:ast_id; };

    // 未知表达式 kind（理论上不可达）
    ib.status = ib.status | IB_ERR_BUILD_STMT;
    return 0 - 1;
}

// ============================================================
// S5.3 第三批 3.1: build_ls_printf（编译期格式化）
// 照 C 版 ir_builder.c 逐行翻译
// ============================================================

ls_bit64_symbol build_ls_printf:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;

    // 参数个数
    ls_bit64 n_args = ast_child_count:p,id:ast_id;
    or (n_args < 1) {
        ib.status = ib.status | IB_ERR_BUILD_CALL;
        return 0 - 1;
    };

    // 第 1 个参数必须是字符串字面量
    ls_bit64 fmt_id = ast_child:p,id:ast_id,i:0;
    or ((get_ast_kind:p,id:fmt_id) != 30) {
        ib.status = ib.status | IB_ERR_BUILD_CALL;
        return 0 - 1;
    };

    ls_bit64 fmt_ptr = get_ast_name_ptr:p,id:fmt_id;
    ls_bit64_size fmt_len = get_ast_name_len:p,id:fmt_id;
    or (fmt_ptr == 0) {
        ib.status = ib.status | IB_ERR_BUILD_CALL;
        return 0 - 1;
    };

    ls_bit64 arg_idx = 1;
    ls_bit64 seg_start = 0;
    ls_bit64 i = 0;

    loop (; i < fmt_len ; ; ;) {
        ls_bit64 c = ls_char_at:fmt_ptr,i:i;
        or (c == 37) {   // '%'
            // 先输出前面的片段
            or (i > seg_start) {
                ls_bit64_size seg_len = i - seg_start;
                ls_bit64 str_v = ls_ir_new_vreg:ib,fid:ib.current_func;
                ls_ir_emit_str:ib,fid:ib.current_func,dst:str_v,str_ptr:(fmt_ptr + seg_start),str_len:seg_len;

                ls_ir_emit_param:ib,fid:ib.current_func,idx_param:0,src:str_v;
                ls_bit64 len_v = ls_ir_new_vreg:ib,fid:ib.current_func;
                ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:len_v,imm_val:seg_len;
                ls_ir_emit_param:ib,fid:ib.current_func,idx_param:1,src:len_v;

                ls_bit64 dst = ls_ir_new_vreg:ib,fid:ib.current_func;
                ls_bit64 _sls6808 = as_lit:"ls_print_str";
                ls_ir_emit_call:ib,fid:ib.current_func,dst:dst,fname_ptr:_sls6808,fname_len:12;
            };

            // 解析描述符
            i = i + 1;
            or (i >= fmt_len) { i = fmt_len; loopStop; };
            ls_bit64 c2 = ls_char_at:fmt_ptr,i:i;
            or (c2 == 37) {   // '%%'
                ls_bit64 str_vd7263 = ls_ir_new_vreg:ib,fid:ib.current_func;
                ls_bit64 _sls6817 = as_lit:"%";
                ls_ir_emit_str:ib,fid:ib.current_func,dst:str_vd7263,str_ptr:_sls6817,str_len:1;
                ls_ir_emit_param:ib,fid:ib.current_func,idx_param:0,src:str_vd7263;
                ls_bit64 len_vd7267 = ls_ir_new_vreg:ib,fid:ib.current_func;
                ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:len_vd7267,imm_val:1;
                ls_ir_emit_param:ib,fid:ib.current_func,idx_param:1,src:len_vd7267;
                ls_bit64 dstd7270 = ls_ir_new_vreg:ib,fid:ib.current_func;
                ls_bit64 _sls6823 = as_lit:"ls_print_str";
                ls_ir_emit_call:ib,fid:ib.current_func,dst:dstd7270,fname_ptr:_sls6823,fname_len:12;
                i = i + 1;
                seg_start = i;
            };
            or (c2 != 37) {
                or (c2 == 100) {   // 'd'
                    // ls_print_int
                    or (arg_idx >= n_args) {
                        ib.status = ib.status | IB_ERR_BUILD_CALL;
                        return 0 - 1;
                    };
                    ls_bit64 arg_id = ast_child:p,id:ast_id,i:arg_idx;
                    ls_bit64_symbol arg_v = build_expr:ib,ast_id:arg_id;
                    or (arg_v < 0) { return 0 - 1; };
                    ls_ir_emit_param:ib,fid:ib.current_func,idx_param:0,src:arg_v;
                    ls_bit64 dstd7287 = ls_ir_new_vreg:ib,fid:ib.current_func;
                    ls_bit64 _sls6839 = as_lit:"ls_print_int";
                    ls_ir_emit_call:ib,fid:ib.current_func,dst:dstd7287,fname_ptr:_sls6839,fname_len:12;
                    arg_idx = arg_idx + 1;
                    i = i + 1;
                    seg_start = i;
                };
                or (c2 == 120) {   // 'x'
                    // ls_print_hex
                    or (arg_idx >= n_args) {
                        ib.status = ib.status | IB_ERR_BUILD_CALL;
                        return 0 - 1;
                    };
                    ls_bit64 arg_idd7300 = ast_child:p,id:ast_id,i:arg_idx;
                    ls_bit64_symbol arg_vd7301 = build_expr:ib,ast_id:arg_idd7300;
                    or (arg_vd7301 < 0) { return 0 - 1; };
                    ls_ir_emit_param:ib,fid:ib.current_func,idx_param:0,src:arg_vd7301;
                    ls_bit64 dstd7304 = ls_ir_new_vreg:ib,fid:ib.current_func;
                    ls_bit64 _sls6855 = as_lit:"ls_print_hex";
                    ls_ir_emit_call:ib,fid:ib.current_func,dst:dstd7304,fname_ptr:_sls6855,fname_len:12;
                    arg_idx = arg_idx + 1;
                    i = i + 1;
                    seg_start = i;
                };
                or (c2 != 100 && c2 != 120) {
                    // 不支持的描述符（%s 暂不支持）
                    ib.status = ib.status | IB_ERR_BUILD_CALL;
                    return 0 - 1;
                };
            };
        };
        or (c != 37) {
            i = i + 1;
        };
    };

    // 输出尾部片段
    or (i > seg_start) {
        ls_bit64 seg_lend7325 = i - seg_start;
        ls_bit64 str_vd7326 = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_str:ib,fid:ib.current_func,dst:str_vd7326,str_ptr:(fmt_ptr + seg_start),str_len:seg_lend7325;
        ls_ir_emit_param:ib,fid:ib.current_func,idx_param:0,src:str_vd7326;
        ls_bit64 len_vd7329 = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:len_vd7329,imm_val:seg_lend7325;
        ls_ir_emit_param:ib,fid:ib.current_func,idx_param:1,src:len_vd7329;
        ls_bit64 dstd7332 = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_bit64 _sls6882 = as_lit:"ls_print_str";
        ls_ir_emit_call:ib,fid:ib.current_func,dst:dstd7332,fname_ptr:_sls6882,fname_len:12;
    };

    return 0;
}



// ============================================================
// S5.3 第一批：build_call（最简版，无 ls_printf）
// 顺序照 C 版 ir_builder.c：先全部求值，再统一 emit PARAM
// ============================================================
// ★ 2026-12-16：按函数名查它的 ret_struct_size（0=非结构体返回）
ls_bit64 ir_func_ret_struct_size:(IrBuilder*)ib,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len{
    IrFuncSoA *rfs = ib.funcs;
    ls_bit64 *rn[] = rfs.name_ptr;
    ls_bit64 *rl[] = rfs.name_len;
    ls_bit64 *rss[] = rfs.ret_struct_size;
    ls_bit64 ri = 0;
    loop (; ri < rfs.n_funcs ; ri = ri + 1 ;0;) {
        or (rl[ri] == name_len) {
            ls_bit64 rnp = rn[ri];
            ls_bit64 rseq = str_eq:rnp,len:name_len,lit:name_ptr,lit_len:name_len;
            or (rseq == 1) { return rss[ri]; };
        };
    };
    return 0;
}

// ★ 2026-12-16 16:30 对齐 C 版 ir_builder.c:3238 emit_require_guards：
//   传参契约运行期守卫。在「实参已求值、尚未 emit PARAM」时：
//   把被调函数每个带 REQUIRE: 的形参名临时绑到实参 vreg，求谓词，
//   发射 IR_CONTRACT_CHECK（cond=0 → stderr "contract violation: REQUIRE(<name>): ..." → exit(1)）。
ls_bit64 emit_require_guards:(IrBuilder*)ib,fname_ptr:(ls_bit64)fname_ptr,fname_len:(ls_bit64)fname_len,args:(ls_bit64*)args,n_args:(ls_bit64)n_args{
    SymTab *cst = ib.st;
    or (cst == 0) { return 0; };
    Parser *p = ib.p;
    ls_bit64_symbol fsym = symtab_lookup_global:cst,name_ptr:fname_ptr,name_len:fname_len;
    or (fsym >= cst.n_syms) { return 0; };
    ls_bit64 *fsn[] = cst.sym_node;
    ls_bit64 fnnode = fsn[fsym];
    or (fnnode == 0) { return 0; };
    or ((get_ast_kind:p,id:fnnode) != 3) { return 0; };

    ls_bit64 nch = ast_child_count:p,id:fnnode;
    ls_bit64 pcount = 0;
    ls_bit64 ci9 = 0;
    loop (; ci9 < nch ; ci9 = ci9 + 1 ;0;) {
        ls_bit64 pc9 = ast_child:p,id:fnnode,i:ci9;
        or ((get_ast_kind:p,id:pc9) != 5) { return 0; };
        // 谓词 cond 存在 ast_int 里，op == 99 (AST_OP_REQUIRE)
        or ((get_ast_op:p,id:pc9) == 99 && pcount < n_args) {
            ls_bit64 cond9 = get_ast_int:p,id:pc9;
            or (cond9 != 0 && args[pcount] >= 0) {
                // 临时绑定所有形参名 → 实参 vreg（谓词可能引用多个形参）
                ls_bit64 saved_nv = ib.n_vars;
                scope_push:ib;
                ls_bit64 kj = 0;
                ls_bit64 pcix = 0;
                loop (; kj < nch && pcix < n_args ; kj = kj + 1 ;0;) {
                    ls_bit64 pkj = ast_child:p,id:fnnode,i:kj;
                    or ((get_ast_kind:p,id:pkj) == 5) {
                        ls_bit64 pkn = get_ast_name_ptr:p,id:pkj;
                        ls_bit64 pkl = get_ast_name_len:p,id:pkj;
                        or (args[pcix] >= 0) {
                            var_insert:ib,name_ptr:pkn,name_len:pkl,vreg:args[pcix],is_pointer:0;
                        };
                        pcix = pcix + 1;
                    };
                };
                ls_bit64_symbol cond_v = build_expr:ib,ast_id:cond9;
                // 撤掉临时绑定
                ib.n_vars = saved_nv;
                scope_pop:ib;
                or (cond_v >= 0) {
                    // 标签：REQUIRE(<形参名>): <谓词原文>
                    ls_bit64 lb = ls_alloc:200;
                    ls_bit64 lpy = lb;
                    ls_bit64 _rq1 = as_lit:"REQUIRE(";
                    ls_memcpy:lpy,src:_rq1,n:8;
                    ls_bit64 nl9 = get_ast_name_ptr:p,id:pc9;
                    ls_bit64 nll9 = get_ast_name_len:p,id:pc9;
                    ls_memcpy:(lpy + 8),src:nl9,n:nll9;
                    ls_bit64 _rq2 = as_lit:"): ";
                    ls_memcpy:(lpy + 8 + nll9),src:_rq2,n:3;
                    ls_bit64 tb9 = ls_alloc:120;
                    ls_bit64 tl9 = cond_text_buf:p,n:cond9,out:tb9,cap:120;
                    ls_bit64 lpb2 = lpy + 8;
                    ls_memcpy:(lpb2 + nll9 + 3),src:tb9,n:tl9;
                    ls_bit64 lbl_len = 8 + nll9 + 3 + tl9;
                    ls_ir_emit_contract_check:ib,fid:ib.current_func,cond_v:cond_v,arg_v:0,fname_ptr:lpy,fname_len:lbl_len,cond_hash:(0 - 1);
                };
            };
        };
        pcount = pcount + 1;
    };
    return 0;
}

ls_bit64_symbol build_call:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 callee_id = get_ast_child1:p,id:ast_id;
    or (callee_id == 0 || (get_ast_kind:p,id:callee_id) != 26) {
        ib.status = ib.status | IB_ERR_BUILD_CALL;
        return 0 - 1;
    };
    ls_bit64 fname_ptr = get_ast_name_ptr:p,id:callee_id;
    ls_bit64_size fname_len = get_ast_name_len:p,id:callee_id;

    /* ★ 2026-12-16（对齐 C 版 module §1.2.3）：限定名调用 `qual_a.f:10`
     *   child5 = 模块名 IDENT 节点 → 把 label 编码成 `mod:fn`（冒号分隔），
     *   codegen 侧拆开后拼 `_mod_fn`。 */
    ls_bit64 qnode = get_ast_child5:p,id:ast_id;
    or (qnode != 0) {
        ls_bit64 qmp = get_ast_name_ptr:p,id:qnode;
        ls_bit64 qml = get_ast_name_len:p,id:qnode;
        ls_bit64 qb = ls_alloc:(qml + fname_len + 2);
        ls_memcpy:qb,src:qmp,n:qml;
        ls_plat_store1:(qb + qml),v:58;
        ls_memcpy:(qb + qml + 1),src:fname_ptr,n:fname_len;
        ls_bit64 qbl = qml + 1 + fname_len;
        ls_bit64 *qgp[] = g_qlabel_ptr;
        ls_bit64 *qgl[] = g_qlabel_len;
        qgp[0] = qb;
        qgl[0] = qbl;
        fname_ptr = qgp[0];
        fname_len = qgl[0];
    };

    // S5.3 第三批 3.1: ls_printf 走 build_ls_printf
    ls_bit64 _lt = as_lit:"ls_printf";
    or (fname_len == 9 && (str_eq:fname_ptr,len:fname_len,lit:_lt,lit_len:9) == 1) {
        return build_ls_printf:ib,ast_id:ast_id;
    };

    ls_bit64 n_args = ast_child_count:p,id:ast_id;
    or (n_args > 64) { n_args = 64; };
    // ★ 2026-12-16：callee 返回大结构体（>16）→ sret，隐藏参数 0 = 缓冲地址
    ls_bit64 _callee_rss = ir_func_ret_struct_size:ib,name_ptr:fname_ptr,name_len:fname_len;
    ls_bit64 _sret_mode = 0;
    or (_callee_rss > 16) { _sret_mode = 1; };

    // 1. 先全部求值到 args_m
    ls_mem *args_m = ls_alloc:(64 * 8);
    ls_mem *flt_m = ls_alloc:(64 * 8);
    ls_bit64 *args[] = args_m;
    ls_bit64 *flt[] = flt_m;
    ls_bit64 i = 0;
    loop (; i < n_args ; i = i + 1 ;0;) {
        ls_bit64 arg_id = ast_child:p,id:ast_id,i:i;
        ls_bit64_symbol arg_v = build_expr:ib,ast_id:arg_id;
        or (arg_v < 0) { return 0 - 1; };
        // ★ struct 实体实参按值传：对齐 C，传「数据块首地址」= ADDR 数据块 vreg
        //   （build_expr 返回的是 holder，值虽等价，但 C 是 ADDR v_block，要逐字节对齐）
        ls_bit64 is_struct_arg = 0;
        or ((get_ast_kind:p,id:arg_id) == 26) {
            ls_bit64 sabp = get_ast_name_ptr:p,id:arg_id;
            ls_bit64 sabl = get_ast_name_len:p,id:arg_id;
            ls_bit64 sav = var_lookup_idx:ib,name_ptr:sabp,name_len:sabl;
            or (sav != VAR_NOT_FOUND) {
                ls_bit64 *vsb4[] = ib.var_struct_block;
                ls_bit64 sablk = vsb4[sav];
                or (sablk != 0 - 1) {
                    ls_bit64 sadd = ls_ir_new_vreg:ib,fid:ib.current_func;
                    ls_ir_emit_addr:ib,fid:ib.current_func,dst:sadd,src1:sablk;
                    arg_v = sadd;
                    is_struct_arg = 1;   // ADDR 结果是新值，不需快照
                };
            };
        };
        // ★ 2026-12-03（对齐 C build_call:3353）：实参是变量本身 → 先 MOV 快照成值，
        //   防后续 PARAM / 其它实参求值改写变量 vreg。
        or (g_fsnap[0] == 0 && is_struct_arg == 0) {
            or ((var_is_alias:ib,v:arg_v) == 1) {
                ls_bit64 at = ls_ir_new_vreg:ib,fid:ib.current_func;
                ls_ir_emit_mov:ib,fid:ib.current_func,dst:at,src1:arg_v;
                or ((vreg_get_float:ib,fid:ib.current_func,vreg:arg_v) == 1) {
                    vreg_set_float:ib,fid:ib.current_func,vreg:at;
                };
                arg_v = at;
            };
        };
        args[i] = arg_v;
        flt[i] = vreg_get_float:ib,fid:ib.current_func,vreg:arg_v;
    };

    // ★ 2026-12-16 16:30：传参契约 REQUIRE 运行期守卫（对齐 C emit_require_guards）
    emit_require_guards:ib,fname_ptr:fname_ptr,fname_len:fname_len,args:args,n_args:n_args;

    // 2. 再统一 emit PARAM
    //   ★ force 模式（return f(...)）：对齐 C emit_call_params_ex(snapshot=1)，
    //     每个实参「先 MOV 快照再 PARAM」，与普通模式（求值内已快照）不同。
    ls_bit64_size int_count = 0;
    ls_bit64_size float_count = 0;
    or (_sret_mode == 1) {
        ls_bit64 _sbv = g_sret_buf[0];
        ls_ir_emit_param:ib,fid:ib.current_func,idx_param:0,src:_sbv;
        int_count = 1;
    };
    i = 0;
    loop (; i < n_args ; i = i + 1 ;0;) {
        // struct 实体实参已在上方 ADDR（新值），快照模式也不再重复 MOV（对齐 C）
        ls_bit64 arg_is_struct = 0;
        or (i < n_args) {
            ls_bit64 aid2 = ast_child:p,id:ast_id,i:i;
            or ((get_ast_kind:p,id:aid2) == 26) {
                ls_bit64 ap2 = get_ast_name_ptr:p,id:aid2;
                ls_bit64 al2 = get_ast_name_len:p,id:aid2;
                ls_bit64 savi = var_lookup_idx:ib,name_ptr:ap2,name_len:al2;
                or (savi != VAR_NOT_FOUND) {
                    ls_bit64 *vsb5[] = ib.var_struct_block;
                    or (vsb5[savi] != 0 - 1) { arg_is_struct = 1; };
                };
            };
        };
        or (g_fsnap[0] == 1 && arg_is_struct == 0) {
            ls_bit64 av2 = args[i];
            ls_bit64 atd7401 = ls_ir_new_vreg:ib,fid:ib.current_func;
            ls_ir_emit_mov:ib,fid:ib.current_func,dst:atd7401,src1:av2;
            or ((vreg_get_float:ib,fid:ib.current_func,vreg:av2) == 1) {
                vreg_set_float:ib,fid:ib.current_func,vreg:atd7401;
            };
            args[i] = atd7401;
            flt[i] = vreg_get_float:ib,fid:ib.current_func,vreg:atd7401;
        };
        or (flt[i] == 1) {
            ls_ir_emit_param:ib,fid:ib.current_func,idx_param:float_count,src:args[i];
            float_count = float_count + 1;
        };
        or (flt[i] == 0) {
            ls_ir_emit_param:ib,fid:ib.current_func,idx_param:int_count,src:args[i];
            int_count = int_count + 1;
        };
    };
    or (g_fsnap[0] == 1) { g_fsnap[0] = 0; };

    ls_bit64 dst = ls_ir_new_vreg:ib,fid:ib.current_func;

    // ★ 查函数返回类型，标记 dst 是否浮点（照 C 版）
    //   否则 `ls_bit1_bit11_bit52 x = add_f(...)` 会用 MOV 而不是 MOV_F
    SymTab *cst = ib.st;
    or (cst != 0) {
        ls_bit64_symbol fsym = symtab_lookup_global:cst,name_ptr:fname_ptr,name_len:fname_len;
        or (fsym < cst.n_syms) {
            ls_bit64 *fsn[] = cst.sym_node;
            ls_bit64 fnnode = fsn[fsym];
            or (fnnode != 0 && (get_ast_kind:p,id:fnnode) == 3) {
                ls_bit64 rt = get_ast_child3:p,id:fnnode;
                or (rt != 0 && (get_ast_kind:p,id:rt) == 29) {
                    ls_bit64 rtp = get_ast_name_ptr:p,id:rt;
                    ls_bit64 rtl = get_ast_name_len:p,id:rt;
                    ls_bit64 _lt1 = as_lit:"ls_bit1_bit8_bit23";
                    ls_bit64 _lt2 = as_lit:"ls_bit1_bit11_bit52";
                    ls_bit64 _lt3 = as_lit:"ls_bit64_bit64";
                    ls_bit64 _isflt = 0;
                    or ((str_eq:rtp,len:rtl,lit:_lt1,lit_len:18) == 1) { _isflt = 1; };
                    or ((str_eq:rtp,len:rtl,lit:_lt2,lit_len:19) == 1) { _isflt = 1; };
                    or ((str_eq:rtp,len:rtl,lit:_lt3,lit_len:14) == 1) { _isflt = 1; };
                    or (_isflt == 1) {
                        vreg_set_float:ib,fid:ib.current_func,vreg:dst;
                    };
                };
            };
        };
    };

    ls_ir_emit_call:ib,fid:ib.current_func,dst:dst,fname_ptr:fname_ptr,fname_len:fname_len;
    return dst;
}



// ============================================================
// S5.2: build_stmt 系列
// ============================================================

ls_bit64_symbol build_stmt:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
ls_bit64_symbol build_block:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
ls_bit64_symbol build_var_decl:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
ls_bit64_symbol build_assign:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
// ★ 2026-12-08：gvar（模块级变量）前向声明
ls_bit64 gvar_sym_name:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,out:(ls_bit64)out;
ls_bit64 gvar_insert:(IrBuilder*)ib,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,is_float:(ls_bit64)is_float,is_ptr:(ls_bit64)is_ptr,bytes:(ls_bit64)bytes;
ls_bit64 gvar_lookup:(IrBuilder*)ib,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len;
ls_bit64 gvar_set_init:(IrBuilder*)ib,gid:(ls_bit64)gid,val:(ls_bit64)val;
ls_bit64 gvar_set_struct:(IrBuilder*)ib,gid:(ls_bit64)gid,struct_sym:(ls_bit64)struct_sym;
ls_bit64 ls_ir_emit_global:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,lbl_ptr:(ls_bit64)lbl_ptr,lbl_len:(ls_bit64)lbl_len;
ls_bit64_symbol build_return:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
ls_bit64_symbol build_if:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
ls_bit64_symbol build_for:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
ls_bit64_symbol build_or_chain:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
ls_bit64_symbol build_or_chain_switch:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
ls_bit64 ir_sw_int_to_dec:(ls_bit64)buf,cap:(ls_bit64)cap,v:(ls_bit64)v;
ls_bit64_symbol build_func:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
ls_bit64 ir_fh_mix64:(ls_bit64)hin,vin:(ls_bit64)v;
ls_bit64 ir_fh_map_vreg:(ls_bit64)mp,v:(ls_bit64)v,nextp:(ls_bit64)nextp;
ls_bit64 ir_fh_map_label:(ls_bit64)mp,v:(ls_bit64)v,nextp:(ls_bit64)nextp;
ls_bit64 ir_func_body_hash:(IrBuilder*)ib,fid:(ls_bit64)fid;
open ls_bit64_symbol build_module:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;

// 块
ls_bit64_symbol build_block:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    scope_push:ib;
    ls_bit64 n = ast_child_count:p,id:ast_id;
    ls_bit64 i = 0;
    loop (; i < n ; i = i + 1 ;0;) {
        ls_bit64 st = ast_child:p,id:ast_id,i:i;
        build_stmt:ib,ast_id:st;
    };
    scope_pop:ib;
    return 0;
}
ls_bit64 vreg_set_float:(IrBuilder*)ib,fid:(ls_bit64)fid,vreg:(ls_bit64)vreg{
    or (vreg < 0 || vreg >= 8192) { return 0; };
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnvf[] = fs.vreg_is_float_start;
    ls_bit64 *vf[] = fnvf[fid];
    vf[vreg] = 1;
    return 0;
}

open ls_bit64 vreg_get_float:(IrBuilder*)ib,fid:(ls_bit64)fid,vreg:(ls_bit64)vreg{
    or (vreg < 0 || vreg >= 8192) { return 0; };
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnvf[] = fs.vreg_is_float_start;
    ls_bit64 *vf[] = fnvf[fid];
    return vf[vreg];
}

// ★ 2026-12-13（f32 单精度）：vreg 浮点位宽（0=非f32,32=单精度,64=双精度）
open ls_bit64 vreg_get_float_bits:(IrBuilder*)ib,fid:(ls_bit64)fid,vreg:(ls_bit64)vreg{
    or (vreg < 0 || vreg >= 8192) { return 0; };
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnvfb[] = fs.vreg_float_bits_start;
    ls_bit64 *vfb[] = fnvfb[fid];
    return vfb[vreg];
}

open ls_bit64 vreg_set_float_bits:(IrBuilder*)ib,fid:(ls_bit64)fid,vreg:(ls_bit64)vreg,v:(ls_bit64)v{
    or (vreg < 0 || vreg >= 8192) { return 0; };
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnvfb[] = fs.vreg_float_bits_start;
    ls_bit64 *vfb[] = fnvfb[fid];
    vfb[vreg] = v;
    return 0;
}
// S8.10：无符号标记（局部变量 / 字面量）
ls_bit64 vreg_set_unsigned:(IrBuilder*)ib,fid:(ls_bit64)fid,vreg:(ls_bit64)vreg,v:(ls_bit64)v{
    or (vreg < 0 || vreg >= 8192) { return 0; };
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnuu[] = fs.vreg_is_unsigned_start;
    ls_bit64 *vu[] = fnuu[fid];
    vu[vreg] = v;
    return 0;
}

open ls_bit64 vreg_get_unsigned:(IrBuilder*)ib,fid:(ls_bit64)fid,vreg:(ls_bit64)vreg{
    or (vreg < 0 || vreg >= 8192) { return 0; };
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnuu[] = fs.vreg_is_unsigned_start;
    ls_bit64 *vu[] = fnuu[fid];
    return vu[vreg];
}

// 类型名 → 位宽（字节）：1/2/4/8。非整数类型返回 0。
// 与 docs/grammar.md §4.1 的 ls_bitN 命名规则一致。
ls_bit64 type_name_width:(ls_bit64)tp,tl:(ls_bit64)tl{
    or (tl <= 0) { return 0; };
    ls_bit64 _lt = as_lit:"ls_bit8";
    or ((str_eq:tp,len:tl,lit:_lt,lit_len:7) == 1)         { return 1; };
    ls_bit64 _lt2 = as_lit:"ls_bit8_symbol";
    or ((str_eq:tp,len:tl,lit:_lt2,lit_len:14) == 1) { return 1; };
    // ★ 2026-12-16（对齐 C 版 ir_builder.c type_name_width）：ls_bool = signed char（1 字节）
    ls_bit64 _ltb = as_lit:"ls_bool";
    or ((str_eq:tp,len:tl,lit:_ltb,lit_len:7) == 1) { return 1; };
    ls_bit64 _lt3 = as_lit:"ls_bit16";
    or ((str_eq:tp,len:tl,lit:_lt3,lit_len:8) == 1)        { return 2; };
    ls_bit64 _lt4 = as_lit:"ls_bit16_symbol";
    or ((str_eq:tp,len:tl,lit:_lt4,lit_len:15) == 1){ return 2; };
    ls_bit64 _lt5 = as_lit:"ls_bit32";
    or ((str_eq:tp,len:tl,lit:_lt5,lit_len:8) == 1)        { return 4; };
    ls_bit64 _lt6 = as_lit:"ls_bit32_symbol";
    or ((str_eq:tp,len:tl,lit:_lt6,lit_len:15) == 1){ return 4; };
    ls_bit64 _lt7 = as_lit:"ls_bit64";
    or ((str_eq:tp,len:tl,lit:_lt7,lit_len:8) == 1)        { return 8; };
    ls_bit64 _lt8 = as_lit:"ls_bit64_symbol";
    or ((str_eq:tp,len:tl,lit:_lt8,lit_len:15) == 1){ return 8; };
    ls_bit64 _lt9 = as_lit:"ls_bit64_uint";
    or ((str_eq:tp,len:tl,lit:_lt9,lit_len:13) == 1)  { return 8; };
    ls_bit64 _lt10 = as_lit:"ls_bit64_uintptr";
    or ((str_eq:tp,len:tl,lit:_lt10,lit_len:16) == 1){ return 8; };
    ls_bit64 _lt11 = as_lit:"ls_bit64_size";
    or ((str_eq:tp,len:tl,lit:_lt11,lit_len:13) == 1)  { return 8; };
    ls_bit64 _lt12 = as_lit:"ls_uint64";
    or ((str_eq:tp,len:tl,lit:_lt12,lit_len:9) == 1)       { return 8; };
    return 0;
}

// 类型名 → 是否有符号（与 C 端 src/ir/ir_builder.c 的 type_name_is_unsigned 严格对齐）
//
// 连山命名规则（docs/grammar.md §4.1）：
//   ls_bitN         无符号整数  ≡ C 的 uintN_t
//   ls_bitN_symbol  有符号整数  ≡ C 的 intN_t
//   浮点 / ls_bool  不参与整数无符号语义
//
// ⚠️ 不能简化为「名字含 uint」——那样 ls_bit64 完全不会被认出来，
//    % / >> 比较会退回有符号，与 C 的 uint64_t 不一致。
ls_bit64 type_name_is_unsigned:(ls_bit64)tp,tl:(ls_bit64)tl{
    or (tl <= 0) { return 0; };

    // 1. 有符号优先排除：名字里带 _symbol
    ls_bit64 i = 0;
    loop (; i + 7 <= tl ; i = i + 1 ;0;) {
        ls_bit64 _symlit = as_lit:"_symbol";
        or ((str_eq:(tp + i),len:7,lit:_symlit,lit_len:7) == 1) { return 0; };
    };

    // 2. 浮点不算无符号整数
    ls_bit64 _lt = as_lit:"ls_bit1_bit8_bit23";
    or ((str_eq:tp,len:tl,lit:_lt,lit_len:18) == 1)  { return 0; };
    ls_bit64 _lt2 = as_lit:"ls_bit1_bit11_bit52";
    or ((str_eq:tp,len:tl,lit:_lt2,lit_len:19) == 1) { return 0; };
    ls_bit64 _lt3 = as_lit:"ls_bit64_bit64";
    or ((str_eq:tp,len:tl,lit:_lt3,lit_len:14) == 1)    { return 0; };

    // 3. 无符号整数白名单
    ls_bit64 _lt4 = as_lit:"ls_bit8";
    or ((str_eq:tp,len:tl,lit:_lt4,lit_len:7)  == 1) { return 1; };
    ls_bit64 _lt5 = as_lit:"ls_bit16";
    or ((str_eq:tp,len:tl,lit:_lt5,lit_len:8) == 1) { return 1; };
    ls_bit64 _lt6 = as_lit:"ls_bit32";
    or ((str_eq:tp,len:tl,lit:_lt6,lit_len:8) == 1) { return 1; };
    ls_bit64 _lt7 = as_lit:"ls_bit64";
    or ((str_eq:tp,len:tl,lit:_lt7,lit_len:8) == 1) { return 1; };

    ls_bit64 _lt8 = as_lit:"ls_bit64_uint";
    or ((str_eq:tp,len:tl,lit:_lt8,lit_len:13)    == 1) { return 1; };
    ls_bit64 _lt9 = as_lit:"ls_bit64_uintptr";
    or ((str_eq:tp,len:tl,lit:_lt9,lit_len:16) == 1) { return 1; };
    ls_bit64 _lt10 = as_lit:"ls_bit64_size";
    or ((str_eq:tp,len:tl,lit:_lt10,lit_len:13)    == 1) { return 1; };
    ls_bit64 _lt11 = as_lit:"ls_uint64";
    or ((str_eq:tp,len:tl,lit:_lt11,lit_len:9)         == 1) { return 1; };

    // 4. ls_bool 是三值逻辑，比较/逻辑结果，不做无符号算术
    ls_bit64 _lt12 = as_lit:"ls_bool";
    or ((str_eq:tp,len:tl,lit:_lt12,lit_len:7) == 1) { return 0; };

    return 0;
}
// 变量声明
ls_bit64_symbol build_var_decl:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 name_ptr = get_ast_name_ptr:p,id:ast_id;
    ls_bit64_size name_len = get_ast_name_len:p,id:ast_id;
    ls_bit64 vtype = get_ast_child1:p,id:ast_id;
    ls_bit64 init  = get_ast_child2:p,id:ast_id;

    // ★ 2026-12-16：变量类型名（供 sizeByte(变量) 算宽度）
    ls_bit64 vt_name_ptr = 0;
    ls_bit64 vt_name_len = 0;
    or (vtype != 0 && (get_ast_kind:p,id:vtype) == 29) {
        vt_name_ptr = get_ast_name_ptr:p,id:vtype;
        vt_name_len = get_ast_name_len:p,id:vtype;
    };

    ls_bit64 n_dims = 0;
    ls_bit64 is_ptr = 0;
    // ⚠️ 必须 ls_bit64_symbol：动态数组 array_size = -1（哨兵），
    //    无符号下会变成 2^64-1 → 进入清零点循环 = 死循环
    ls_bit64_symbol array_size = 0;

    or (vtype != 0 && (get_ast_kind:p,id:vtype) == 29) {
        n_dims = ast_get_n_dims:p,id:vtype;
        array_size = ast_get_array_size:p,id:vtype;
        ls_bit64 flags = get_ast_flags:p,id:vtype;
        or ((flags & 15) > 0) { is_ptr = 1; };
        // 动态数组 T arr[]：array_size == -1（哨兵），语义等同指针
        or (array_size == 0 - 1) { is_ptr = 1; };
    };


    // ===== 动态数组 T arr[]：语义等同 T *arr =====
    // 照 C 版：先清零，再有 init 就赋值
    or (array_size == 0 - 1) {
        ls_bit64 dvreg = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:dvreg,imm_val:0;
        or (init != 0) {
            ls_bit64_symbol dsrc = build_expr:ib,ast_id:init;
            or (dsrc >= 0) {
                ls_ir_emit_mov:ib,fid:ib.current_func,dst:dvreg,src1:dsrc;
            };
        };
        ls_bit64 dvidx = var_insert:ib,name_ptr:name_ptr,name_len:name_len,vreg:dvreg,is_pointer:1;
        var_set_type:ib,var_idx:dvidx,type_ptr:vt_name_ptr,type_len:vt_name_len;
        ls_bit64 *vda2[] = ib.var_is_dynarr;
        vda2[dvidx] = 1;   // 动态数组：地址不进 alias
        // ★ 2026-12-16（对齐 C 版数组 header 语义）：
        //   0 = 初始化种类：0=无初始化(裸柔性数组)，1=ls_alloc(N) 定长，2=ls_array_alloc(带 header)，3=其他
        ls_bit64 did_kind = 0;
        ls_bit64 did_bytes = 0;
        or (init != 0) {
            did_kind = 3;
            or ((get_ast_kind:p,id:init) == 25) {
                ls_bit64 dcallee = get_ast_child1:p,id:init;
                or (dcallee != 0 && (get_ast_kind:p,id:dcallee) == 26) {
                    ls_bit64 dfnp = get_ast_name_ptr:p,id:dcallee;
                    ls_bit64 dfnl = get_ast_name_len:p,id:dcallee;
                    ls_bit64 _lsa = as_lit:"ls_alloc";
                    ls_bit64 _lsaa = as_lit:"ls_array_alloc";
                    ls_bit64 _lsr = as_lit:"ls_realloc";
                    or (dfnl == 8 && (str_eq:dfnp,len:8,lit:_lsa,lit_len:8) == 1) { did_kind = 1; };
                    or (dfnl == 8 && (str_eq:dfnp,len:8,lit:_lsr,lit_len:8) == 1) { did_kind = 1; };
                    or (dfnl == 14 && (str_eq:dfnp,len:14,lit:_lsaa,lit_len:14) == 1) { did_kind = 2; };
                    // ls_alloc(N) 定长：取第一个实参 INT_LIT
                    or (did_kind == 1) {
                        ls_bit64 dargc = ast_child_count:p,id:init;
                        or (dargc >= 1) {
                            ls_bit64 darg0 = ast_child:p,id:init,i:0;
                            or (darg0 != 0 && (get_ast_kind:p,id:darg0) == AST_INT_LIT) {
                                did_bytes = get_ast_int:p,id:darg0;
                            };
                        };
                    };
                };
            };
        };

        ls_bit64 *vhh2[] = ib.var_has_header;
        ls_bit64 *vfb2[] = ib.var_flex_bound;
        ls_bit64 *vab2[] = ib.var_alloc_bytes;
        or (did_kind == 1 || did_kind == 2) {
            vfb2[dvidx] = 1;
            or (did_kind == 2) { vhh2[dvidx] = 1; };
            or (did_kind == 1 && did_bytes > 0) { vab2[dvidx] = did_bytes; };
        };
        or (did_kind == 0) {
            // 裸 `T a[];` —— 柔性数组：首次 ls_alloc / 首次 a[i]= 才绑定
            vhh2[dvidx] = 1;
            vfb2[dvidx] = 0;
        };
        or (did_kind == 3) { vhh2[dvidx] = 1; vfb2[dvidx] = 1; };
        return 0;
    };

    // ★ 2026-12-16（对齐 C 版 §9.18 C99 VLA）：`ls_bit64 a[k]` / `m[n][n]`
    //   array_size == -2，维度为 0 或负数（负数 = dim 表达式 AST id 取负）。
    //   分配：ls_alloc(elem_w × dim0 × dim1 ...)  运行期算字节数；
    //   登记 n_dims，var_dims 运行期维记 0（步长按下一维静态推进）。
    or (array_size == 0 - 2) {
        ls_bit64 veaw = 8;
        or (vtype != 0) {
            veaw = elem_cell_width:ib,type_node:vtype;
            or (veaw == 0) { veaw = 8; };
        };
        ls_bit64 vtotal = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:vtotal,imm_val:veaw;
        ls_bit64 vdi = 0;
        loop (; vdi < n_dims ; vdi = vdi + 1 ;0;) {
            ls_bit64 vdv = ast_get_array_dim:p,id:vtype,k:vdi;
            ls_bit64 vdimv = 0 - 1;
            // ⚠ ls_bit64 无符号：负数要用高位判（vdv < 0 恒假）
            ls_bit64 vdv_neg = 0;
            or (vdv != 0 && (vdv & 0x8000000000000000) != 0) { vdv_neg = 1; };
            or (vdv != 0 && vdv_neg == 0) {
                vdimv = ls_ir_new_vreg:ib,fid:ib.current_func;
                ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:vdimv,imm_val:vdv;
            };
            or (vdv_neg == 1) {
                ls_bit64 vd_eid = 0 - vdv;
                vdimv = build_expr:ib,ast_id:vd_eid;
            };
            or (vdimv >= 0) {
                ls_bit64 vmul = ls_ir_new_vreg:ib,fid:ib.current_func;
                ls_ir_emit_binary:ib,fid:ib.current_func,op:7,dst:vmul,src1:vtotal,src2:vdimv;
                vtotal = vmul;
            };
        };
        ls_ir_emit_param:ib,fid:ib.current_func,idx_param:0,src:vtotal;
        ls_bit64 vptr = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_bit64 _vla_fn = as_lit:"ls_alloc";
        ls_ir_emit_call:ib,fid:ib.current_func,dst:vptr,fname_ptr:_vla_fn,fname_len:8;

        // 登记：连续块数组（is_pointer=0, n_dims, dims 运行期维填 0）
        ls_mem *vdblk_m = ls_alloc:64;
        ls_bit64 vdblk[] = vdblk_m;
        ls_bit64 vdj = 0;
        loop (; vdj < 8 ; vdj = vdj + 1 ;0;) {
            ls_bit64 vdv2 = 0;
            or (vdj < n_dims) {
                vdv2 = ast_get_array_dim:p,id:vtype,k:vdj;
                or (vdv2 != 0 && (vdv2 & 0x8000000000000000) != 0) { vdv2 = 0; };
            };
            vdblk[vdj] = vdv2;
        };
        ls_bit64 vvidx = var_insert:ib,name_ptr:name_ptr,name_len:name_len,vreg:vptr,is_pointer:0;
        var_set_type:ib,var_idx:vvidx,type_ptr:vt_name_ptr,type_len:vt_name_len;
        var_set_elem_w:ib,var_idx:vvidx,w:veaw;
        ls_bit64 vdblk_ptr = vdblk_m;
        var_set_array:ib,var_idx:vvidx,n_dims:n_dims,dims_ptr:vdblk_ptr;
        return 0;
    };

    // S5.3: 数组支持（连续块 + 清零 + 存维度）
    or (array_size > 0) {
        // ★ 2026-12-16（对齐 C 版 elem_cell_width）：数组元素字节宽（1/2/4/8）
        ls_bit64 _eaw = 8;
        or (vtype != 0) {
            _eaw = elem_cell_width:ib,type_node:vtype;
            or (_eaw == 0) { _eaw = 8; };
        };

        // 分配连续块
        ls_bit64 vreg_block = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_set_vreg_size:ib,fid:ib.current_func,vreg:vreg_block,size:(array_size * _eaw);
        ls_bit64 vreg_ptr = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_addr:ib,fid:ib.current_func,dst:vreg_ptr,src1:vreg_block;

        // 清零（按元素宽度）
        ls_bit64 ci = 0;
        loop (; ci < array_size ; ci = ci + 1 ;0;) {
            ls_bit64 addr_v = ls_ir_new_vreg:ib,fid:ib.current_func;
            ls_ir_emit_add_imm:ib,fid:ib.current_func,dst:addr_v,src1:vreg_ptr,imm_val:(ci * _eaw);
            ls_bit64 zero = ls_ir_new_vreg:ib,fid:ib.current_func;
            ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:zero,imm_val:0;
            ls_ir_emit_store_width:ib,fid:ib.current_func,addr:addr_v,val:zero,w:_eaw;
        };

        // ★ 2026-12-16（对齐 C 版 ir_builder.c:5094）：定长数组字符串初始化
        //   `T s[N] = "abc"`：写入 slen+1 字节（含 '\0'），按 elem_w 步长
        or (init != 0 && (get_ast_kind:p,id:init) == 30) {
            ls_bit64 slen = get_ast_name_len:p,id:init;
            ls_bit64 sptr = get_ast_name_ptr:p,id:init;
            ls_bit64 need = slen + 1;              // 含结尾 '\0'
            ls_bit64 wcap = array_size;            // 步长上限
            or (need > wcap) { need = wcap; };
            ls_bit64 wi = 0;
            loop (; wi < need ; wi = wi + 1 ;0;) {
                ls_bit64 waddr = ls_ir_new_vreg:ib,fid:ib.current_func;
                ls_ir_emit_add_imm:ib,fid:ib.current_func,dst:waddr,src1:vreg_ptr,imm_val:(wi * _eaw);
                ls_bit64 ch = 0;
                or (wi < slen) {
                    ls_bit64 _cp = sptr + wi;
                    ch = ls_plat_load1:_cp;
                };
                ls_bit64 cv = ls_ir_new_vreg:ib,fid:ib.current_func;
                ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:cv,imm_val:ch;
                ls_ir_emit_store_width:ib,fid:ib.current_func,addr:waddr,val:cv,w:_eaw;
            };
        };

        // ★ 2026-12-16（对齐 C 版 ib_emit_init_list）：初始化列表 {a,b,c} / {[i]=v}
        //   child 表交替存 (index, elem)：index=0 顺序 | AST_INT_LIT [i] | AST_IDENT .f
        or (init != 0 && (get_ast_kind:p,id:init) == 38) {
            ls_bit64 cc = ast_child_count:p,id:init;
            ls_bit64 n_el = cc / 2;
            // 本层步长：多维数组时「本层之后的维乘积」× elem_w
            ls_bit64 slot = _eaw;
            or (n_dims > 1) {
                ls_bit64 per = _eaw;
                ls_bit64 dd = 1;
                loop (; dd < n_dims && dd < 8 ; dd = dd + 1 ;0;) {
                    ls_bit64 dv = ast_get_array_dim:p,id:vtype,k:dd;
                    or (dv > 0) { per = per * dv; };
                };
                slot = per;
            };
            ls_bit64 li = 0;
            loop (; li < n_el ; li = li + 1 ;0;) {
                ls_bit64 pk = ast_child:p,id:init,i:(li * 2);
                ls_bit64 e = ast_child:p,id:init,i:(li * 2 + 1);
                or (e != 0) {
                    ls_bit64 pos = li;
                    or (pk != 0 && (get_ast_kind:p,id:pk) == AST_INT_LIT) {
                        pos = get_ast_int:p,id:pk;
                    };
                    ls_bit64 ek = get_ast_kind:p,id:e;
                    ls_bit64 step = slot;
                    or (ek != 38) { step = _eaw; };
                    ls_bit64 eaddr = ls_ir_new_vreg:ib,fid:ib.current_func;
                    or (pos == 0) {
                        ls_ir_emit_mov:ib,fid:ib.current_func,dst:eaddr,src1:vreg_ptr;
                    } or (1) {
                        ls_ir_emit_add_imm:ib,fid:ib.current_func,dst:eaddr,src1:vreg_ptr,imm_val:(pos * step);
                    };
                    or (ek == 38) {
                        // 嵌套 INIT_LIST：递归展开（多层数组）
                        ls_bit64 subc = ast_child_count:p,id:e;
                        ls_bit64 sub_n = subc / 2;
                        ls_bit64 si = 0;
                        loop (; si < sub_n ; si = si + 1 ;0;) {
                            ls_bit64 spk2 = ast_child:p,id:e,i:(si * 2);
                            ls_bit64 se = ast_child:p,id:e,i:(si * 2 + 1);
                            or (se != 0) {
                                ls_bit64 spos = si;
                                or (spk2 != 0 && (get_ast_kind:p,id:spk2) == AST_INT_LIT) {
                                    spos = get_ast_int:p,id:spk2;
                                };
                                ls_bit64 saddr = ls_ir_new_vreg:ib,fid:ib.current_func;
                                or (spos == 0) {
                                    ls_ir_emit_mov:ib,fid:ib.current_func,dst:saddr,src1:eaddr;
                                } or (1) {
                                    ls_ir_emit_add_imm:ib,fid:ib.current_func,dst:saddr,src1:eaddr,imm_val:(spos * _eaw);
                                };
                                ls_bit64_symbol sv = build_expr:ib,ast_id:se;
                                or (sv >= 0) {
                                    ls_ir_emit_store_width:ib,fid:ib.current_func,addr:saddr,val:sv,w:_eaw;
                                };
                            };
                        };
                    } or (1) {
                        ls_bit64_symbol ev = build_expr:ib,ast_id:e;
                        or (ev >= 0) {
                            ls_ir_emit_store_width:ib,fid:ib.current_func,addr:eaddr,val:ev,w:_eaw;
                        };
                    };
                };
            };
        };

        // 维度块
        ls_mem *dblk = ls_alloc:64;
        ls_bit64 *dblk_arr[] = dblk;
        ls_bit64 di = 0;
        loop (; di < 8 ; di = di + 1 ;0;) {
            ls_bit64 val = 0;
            or (di < n_dims) { val = ast_get_array_dim:p,id:vtype,k:di; };
            dblk_arr[di] = val;
        };

        // var_insert 返回 var_idx，再 var_set_array 补充维度
        ls_bit64 vidx = var_insert:ib,name_ptr:name_ptr,name_len:name_len,vreg:vreg_ptr,is_pointer:0;
        var_set_type:ib,var_idx:vidx,type_ptr:vt_name_ptr,type_len:vt_name_len;
        var_set_elem_w:ib,var_idx:vidx,w:_eaw;
        ls_bit64 _dblkv = dblk;
        var_set_array:ib,var_idx:vidx,n_dims:n_dims,dims_ptr:_dblkv;
        // ★ 2026-12-13（修 float 数组元素 read-back）：记录元素是否浮点
        //   元素类型名来自 vtype 节点（kind 29）。供 build_subscript 标 vreg_is_float。
        or (vtype != 0 && (get_ast_kind:p,id:vtype) == 29) {
            ls_bit64 etn_ptr = get_ast_name_ptr:p,id:vtype;
            ls_bit64_size etn_len = get_ast_name_len:p,id:vtype;
            ls_bit64 _elf = as_lit:"ls_bit1_bit8_bit23";
            ls_bit64 _elf2 = as_lit:"ls_bit1_bit11_bit52";
            ls_bit64 _elf3 = as_lit:"ls_bit64_bit64";
            or ((str_eq:etn_ptr,len:etn_len,lit:_elf,lit_len:18) == 1 || (str_eq:etn_ptr,len:etn_len,lit:_elf2,lit_len:19) == 1 || (str_eq:etn_ptr,len:etn_len,lit:_elf3,lit_len:14) == 1) {
                var_set_elem_float:ib,var_idx:vidx,v:1;
            };
        };

        return 0;
    };

    // 结构体变量：分配数据块 + ADDR
    ls_bit64 is_struct = 0;
    ls_bit64 struct_sym = 0;
    or (vtype != 0 && (get_ast_kind:p,id:vtype) == 29) {
        ls_bit64 tname_ptr = get_ast_name_ptr:p,id:vtype;
        ls_bit64_size tname_len = get_ast_name_len:p,id:vtype;
        or (1) {
            SymTab *st = ib.st;
            or (st != 0) {
                ls_bit64_symbol sj = symtab_lookup_global:st,name_ptr:tname_ptr,name_len:tname_len;
                or (sj < st.n_syms) {
                    ls_bit64 *sk[] = st.sym_kind;
                    or (sk[sj] == 4) {
                        // ★ 2026-12-09 跨模块：优先看预计算字段布局（跨 Parser AST id 无效）
                        ls_bit64 *tnf[] = st.sym_n_fields;
                        or (tnf[sj] > 0) {
                            is_struct = 1;
                            struct_sym = sj;
                        } or (1) {
                            ls_bit64 *sn[] = st.sym_node;
                            ls_bit64 snode = sn[sj];
                            or (snode != 0 && (get_ast_kind:p,id:snode) == 16) {
                                is_struct = 1;
                                struct_sym = sj;
                            };
                        };
                    };
                };
            };
        };
    };

    or (is_struct == 1 && is_ptr == 0) {
        // 结构体实体：分配数据块 + ADDR
        ls_bit64 vreg_blockd7708 = ls_ir_new_vreg:ib,fid:ib.current_func;
        // ★ 2026-12-11：先取结构体总大小再分配（对齐 C 版 ir_builder.c:5155 struct_size）
        SymTab *sst = ib.st;
        ls_bit64 ssz = 0;
        or (sst != 0) {
            ls_bit64 *sssz[] = sst.sym_struct_size;
            ssz = sssz[struct_sym];
        };
        or (ssz <= 0) { ssz = 8; };
        ls_ir_set_vreg_size:ib,fid:ib.current_func,vreg:vreg_blockd7708,size:ssz;
        ls_bit64 vreg_ptrd7709 = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_addr:ib,fid:ib.current_func,dst:vreg_ptrd7709,src1:vreg_blockd7708;

        ls_bit64 vidxd7712 = var_insert:ib,name_ptr:name_ptr,name_len:name_len,vreg:vreg_ptrd7709,is_pointer:0;
        var_set_type:ib,var_idx:vidxd7712,type_ptr:vt_name_ptr,type_len:vt_name_len;
        var_set_struct:ib,var_idx:vidxd7712,struct_sym:struct_sym;
        ls_bit64 *vsb2[] = ib.var_struct_block;
        vsb2[vidxd7712] = vreg_blockd7708;   // 记数据块 vreg（实参按值传时 ADDR 它）

        // ★ 2026-12-16（对齐 C 版 ib_emit_init_list 结构体分支）：
        //   P p = {.y = 7, .x = 3} / P p = {0, 1}（顺序位）
        or (init != 0 && (get_ast_kind:p,id:init) == 38) {
            ls_bit64 cc2 = ast_child_count:p,id:init;
            ls_bit64 n_el2 = cc2 / 2;
            SymTab *st2 = ib.st;
            or (st2 != 0) {
                ls_bit64 *sfb2[] = st2.sym_field_base;
                ls_bit64 fbase2 = sfb2[struct_sym];
                ls_bit64 *fptr2[] = st2.field_name_ptr;
                ls_bit64 *flen2[] = st2.field_name_len;
                ls_bit64 *foff2[] = st2.field_offset;
                ls_bit64 *tnf2[] = st2.sym_n_fields;
                ls_bit64 nf2 = tnf2[struct_sym];
                ls_bit64 li2 = 0;
                loop (; li2 < n_el2 ; li2 = li2 + 1 ;0;) {
                    ls_bit64 pk2 = ast_child:p,id:init,i:(li2 * 2);
                    ls_bit64 e2 = ast_child:p,id:init,i:(li2 * 2 + 1);
                    or (e2 != 0) {
                        ls_bit64 fi2 = li2;
                        ls_bit64 want_name = 0;
                        or (pk2 != 0 && (get_ast_kind:p,id:pk2) == AST_IDENT) {
                            want_name = 1;
                            fi2 = 0 - 1;
                            ls_bit64 wn_ptr = get_ast_name_ptr:p,id:pk2;
                            ls_bit64 wn_len = get_ast_name_len:p,id:pk2;
                            ls_bit64 fj = 0;
                            loop (; fj < nf2 ; fj = fj + 1 ;0;) {
                                ls_bit64 fk = fbase2 + fj;
                                or (flen2[fk] == wn_len) {
                                    or ((str_eq:(fptr2[fk]),len:wn_len,lit:wn_ptr,lit_len:wn_len) == 1) {
                                        fi2 = fj;
                                    };
                                };
                            };
                        };
                        or (fi2 >= 0 && fi2 < nf2) {
                            ls_bit64 fkk = fbase2 + fi2;
                            ls_bit64 foff2v = foff2[fkk];
                            ls_bit64 eaddr2 = ls_ir_new_vreg:ib,fid:ib.current_func;
                            or (foff2v == 0) {
                                ls_ir_emit_mov:ib,fid:ib.current_func,dst:eaddr2,src1:vreg_ptrd7709;
                            } or (1) {
                                ls_ir_emit_add_imm:ib,fid:ib.current_func,dst:eaddr2,src1:vreg_ptrd7709,imm_val:foff2v;
                            };
                            ls_bit64_symbol ev2 = build_expr:ib,ast_id:e2;
                            or (ev2 >= 0) {
                                ls_ir_emit_store:ib,fid:ib.current_func,addr:eaddr2,val:ev2;
                            };
                        };
                    };
                };
            };
        };

        // ★ 2026-12-16（对齐 C 版 struct 按值返回 ABI）：`P r = mk:1;` 初始化
        or (init != 0 && (get_ast_kind:p,id:init) == AST_CALL) {
            ls_bit64 ccallee = get_ast_child1:p,id:init;
            ls_bit64 cfname_p = get_ast_name_ptr:p,id:ccallee;
            ls_bit64 cfname_l = get_ast_name_len:p,id:ccallee;
            ls_bit64 crss = ir_func_ret_struct_size:ib,name_ptr:cfname_p,name_len:cfname_l;
            or (crss > 16) {
                // sret：把本的块地址当隐藏 arg0 传过去
                g_sret_buf[0] = vreg_ptrd7709;
                ls_bit64_symbol _sr = build_expr:ib,ast_id:init;
            };
            or (crss > 0 && crss <= 16) {
                // ≤16：调用结果在 rax:rdx → 写回块
                ls_bit64_symbol _cr = build_expr:ib,ast_id:init;
                or (_cr >= 0) {
                    ls_ir_emit_ret16_store:ib,fid:ib.current_func,dst:vreg_ptrd7709,src1:vreg_ptrd7709,imm:crss;
                };
            };
            or (crss == 0) {
                // 不是结构体返回的函数（不该出现在这）—— 照常求值
                ls_bit64_symbol _cr2 = build_expr:ib,ast_id:init;
            };
        };

        return 0;
    };

    // 判断类型是否浮点
    ls_bool is_float = LS_FALSE;
    or (vtype != 0 && (get_ast_kind:p,id:vtype) == 29) {
        ls_bit64 tname_ptrd7720 = get_ast_name_ptr:p,id:vtype;
        ls_bit64 tname_lend7721 = get_ast_name_len:p,id:vtype;
        ls_bit64 _lt = as_lit:"ls_bit1_bit8_bit23";
        ls_bit64 _lt2 = as_lit:"ls_bit1_bit11_bit52";
        ls_bit64 _lt3 = as_lit:"ls_bit64_bit64";
        or ((str_eq:tname_ptrd7720,len:tname_lend7721,lit:_lt,lit_len:18) == 1 || (str_eq:tname_ptrd7720,len:tname_lend7721,lit:_lt2,lit_len:19) == 1 || (str_eq:tname_ptrd7720,len:tname_lend7721,lit:_lt3,lit_len:14) == 1) {
            is_float = LS_TRUE;
        };
    };


    // 普通变量（含指针变量）
    ls_bit64 vreg = ls_ir_new_vreg:ib,fid:ib.current_func;
    or (init != 0) {
        ls_bit64_symbol src = build_expr:ib,ast_id:init;
        or (src >= 0) {
            // 照 C 版：两边都是浮点才 MOV_F；整数初值给浮点变量用 MOV 按位搬运
            ls_bit64 src_is_float = vreg_get_float:ib,fid:ib.current_func,vreg:src;
            or (is_float == 1 && src_is_float == 1) {
                ls_ir_emit_float_mov:ib,fid:ib.current_func,dst:vreg,src1:src;
                vreg_set_float:ib,fid:ib.current_func,vreg:vreg;
            };
            or (is_float == 1 && src_is_float == 0) {
                // ★ 2026-12-13（修 BUG-2）：整数初值给浮点变量：必须 I2F（cvtsi2sd）
                //   修复前用 MOV 按位搬运，浮点变量拿到的是整数位模式（垃圾值）。
                ls_ir_emit_unary:ib,fid:ib.current_func,op:48,dst:vreg,src1:src;
                vreg_set_float:ib,fid:ib.current_func,vreg:vreg;
            };
            or (is_float == 0 && src_is_float == 1) {
                // 浮点初值给整数变量：必须 F2I
                ls_ir_emit_float_to_int:ib,fid:ib.current_func,dst:vreg,src1:src;
            };
            or (is_float == 0 && src_is_float == 0) {
                ls_ir_emit_mov:ib,fid:ib.current_func,dst:vreg,src1:src;
                // ★ 2026-12-16 16:00 对齐 C 版 ir_builder.c:5448：
                //   不能从初值 vreg 继承「无符号」标记（那是常量/临时量的属性，
                //   与变量声明类型的符号性不是一回事；曾让 `ls_bit64_symbol x = v;`
                //   变成无符号 → 比较用 setb 而非 setl → 枚举负数检查失效）
            };
        };
    };
    or (init == 0) {
        ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:vreg,imm_val:0;
    };

    // 无符号类型标记（按连山类型名规则，且不是指针）
    or (is_float == 0 && is_ptr == 0 && vtype != 0 &&
        (get_ast_kind:p,id:vtype) == 29) {
        ls_bit64 un_ptr = get_ast_name_ptr:p,id:vtype;
        ls_bit64_size un_len = get_ast_name_len:p,id:vtype;
        or ((type_name_is_unsigned:un_ptr,tl:un_len) == 1) {
            vreg_set_unsigned:ib,fid:ib.current_func,vreg:vreg,v:1;
        };
    };

    // 窄整数类型（ls_bit8/16/32）按声明宽度截断/扩展（照 C 版）
    or (is_float == 0 && is_ptr == 0 && vtype != 0 &&
        (get_ast_kind:p,id:vtype) == 29) {
        ls_bit64 w_ptr = get_ast_name_ptr:p,id:vtype;
        ls_bit64_size w_len = get_ast_name_len:p,id:vtype;
        ls_bit64 dw = type_name_width:w_ptr,tl:w_len;
        or (dw > 0 && dw < 8) {
            ls_bit64 is_uns_w = type_name_is_unsigned:w_ptr,tl:w_len;
            ls_bit64 sign_flag = 1;
            or (is_uns_w == 1) { sign_flag = 0; };
            ls_ir_emit_trunc:ib,fid:ib.current_func,dst:vreg,src1:vreg,width:dw,is_signed:sign_flag;
        };
    };

    // ★ 2026-12-03（对齐 C build_var_decl 5320-5344）：结构体指针变量走独立分支
    //   return，不登记 scope_alias_vreg → 不进 alias（比较/二元值前不快照）。
    //   普通指针（ls_mem *p 等外部类型）走普通路径，进 alias。
    //   判定：is_ptr==1 且 类型名在本模块 SymTab 里是 AST_STRUCT_DECL（含 0 字段前向声明）。
    ls_bit64 sp_flag = is_ptr;
    or (is_ptr == 1 && vtype != 0 && (get_ast_kind:p,id:vtype) == 29) {
        ls_bit64 sp_tp = get_ast_name_ptr:p,id:vtype;
        ls_bit64 sp_tl = get_ast_name_len:p,id:vtype;
        SymTab *sp_st = ib.st;
        or (sp_st != 0) {
            ls_bit64_symbol sp_j = symtab_lookup_global:sp_st,name_ptr:sp_tp,name_len:sp_tl;
            or (sp_j < sp_st.n_syms) {
                ls_bit64 *spk[] = sp_st.sym_kind;
                or (spk[sp_j] == 4) {
                    ls_bit64 *spn[] = sp_st.sym_node;
                    ls_bit64 sp_node = spn[sp_j];
                    or (sp_node != 0 && (get_ast_kind:p,id:sp_node) == 16) {
                        sp_flag = 2;   // 2 = 本模块结构体指针 → 不进 alias
                    };
                };
            };
        };
        // 跨模块结构体指针：本模块 symtab 查不到，查全局结构体名表
        or (sp_flag != 2) {
            or ((st_has:sp_tp,name_len:sp_tl) == 1) { sp_flag = 2; };
        };
    };

    // ★ 2026-12-13（f32）：单精度变量——存值前把 double 窄化为 32 位 float 位模式，
    //   并登记 var_is_f32，读取时再 F32_TO_F64 提升（对齐 C 版 vreg_float_bits=32）。
    ls_bit64 is_f32 = 0;
    or (is_float == 1 && is_ptr == 0 && vtype != 0 && (get_ast_kind:p,id:vtype) == 29) {
        ls_bit64 f32_tp = get_ast_name_ptr:p,id:vtype;
        ls_bit64 f32_tl = get_ast_name_len:p,id:vtype;
        ls_bit64 _f32lit = as_lit:"ls_bit1_bit8_bit23";
        or ((str_eq:f32_tp,len:f32_tl,lit:_f32lit,lit_len:18) == 1) { is_f32 = 1; };
    };
    ls_bit64 vreg_store = vreg;
    or (is_f32 == 1 && (vreg_get_float:ib,fid:ib.current_func,vreg:vreg) == 1) {
        vreg_store = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_f64_to_f32:ib,fid:ib.current_func,dst:vreg_store,src1:vreg;
        vreg_set_float:ib,fid:ib.current_func,vreg:vreg_store;
        vreg_set_float_bits:ib,fid:ib.current_func,vreg:vreg_store,v:32;
    };

    ls_bit64 sp_vidx = var_insert:ib,name_ptr:name_ptr,name_len:name_len,vreg:vreg_store,is_pointer:sp_flag;
    var_set_type:ib,var_idx:sp_vidx,type_ptr:vt_name_ptr,type_len:vt_name_len;
    // ★ 2026-12-16：指针变量的元素宽度（ls_bit16 *p → p[i] 步长 2）
    or (is_ptr == 1 && vt_name_ptr != 0 && vt_name_len > 0) {
        ls_bit64 spw = type_name_width:vt_name_ptr,tl:vt_name_len;
        or (spw > 0) { var_set_elem_w:ib,var_idx:sp_vidx,w:spw; };
    };
    or (is_f32 == 1) { var_set_is_f32:ib,var_idx:sp_vidx,v:1; };
    // 结构体指针变量：登记 struct_sym，供 c.field 指针偏移访问
    or (is_struct == 1) { var_set_struct:ib,var_idx:sp_vidx,struct_sym:struct_sym; };
    return 0;
}

// 赋值
ls_bit64_symbol build_assign:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 lhs_id = get_ast_child1:p,id:ast_id;
    ls_bit64 rhs_id = get_ast_child2:p,id:ast_id;
    ls_bit64 op = get_ast_op:p,id:ast_id;

    ls_bit64_symbol rhs = build_expr:ib,ast_id:rhs_id;
    or (rhs < 0) { return 0 - 1; };

    or ((get_ast_kind:p,id:lhs_id) == 26) {
        ls_bit64 name_ptr = get_ast_name_ptr:p,id:lhs_id;
        ls_bit64_size name_len = get_ast_name_len:p,id:lhs_id;
        ls_bit64 target = var_lookup:ib,name_ptr:name_ptr,name_len:name_len;
        or (target != VAR_NOT_FOUND) {
            // 局部变量命中，走下列普通路径（target != VAR_NOT_FOUND）
        };
        or (target == VAR_NOT_FOUND) {
            // ★ 2026-12-08：局部变量找不到 → 再查模块级变量（全局）
            //   全局赋值 = IR_GLOBAL 取地址 + STORE
            ls_bit64 gid = gvar_lookup:ib,name_ptr:name_ptr,name_len:name_len;
            or (gid == VAR_NOT_FOUND) {
                ib.status = ib.status | IB_ERR_BUILD_LOOKUP;
                return 0 - 1;
            };
            ls_bit64_size sym_len = 7 + name_len;
            ls_bit64 symb = ls_alloc:(sym_len + 1);
            ls_bit64 sl2 = gvar_sym_name:name_ptr,name_len:name_len,out:symb;
            ls_bit64 gaddr_v = ls_ir_new_vreg:ib,fid:ib.current_func;
            ls_ir_emit_global:ib,fid:ib.current_func,dst:gaddr_v,lbl_ptr:symb,lbl_len:sl2;

            // 复合赋值：先 LOAD 再二元再把结果 STORE 回去
            or (op != 22) {
                ls_bit64 irop2 = 0;
                or (op == 23) { irop2 = 5; };
                or (op == 24) { irop2 = 6; };
                or (op == 25) { irop2 = 7; };
                or (op == 26) { irop2 = 8; };
                or (op == 27) { irop2 = 9; };
                ls_bit64 gcur_v = ls_ir_new_vreg:ib,fid:ib.current_func;
                ls_ir_emit_load:ib,fid:ib.current_func,dst:gcur_v,addr:gaddr_v;
                ls_bit64 gnewv2 = ls_ir_new_vreg:ib,fid:ib.current_func;
                ls_ir_emit_binary:ib,fid:ib.current_func,op:irop2,dst:gnewv2,src1:gcur_v,src2:rhs;
                ls_ir_emit_store:ib,fid:ib.current_func,addr:gaddr_v,val:gnewv2;
                return 0;
            };

            ls_ir_emit_store:ib,fid:ib.current_func,addr:gaddr_v,val:rhs;
            return 0;
        };

        // 复合赋值
        or (op != 22) {
            ls_bit64 irop = 0;
            or (op == 23) { irop = 5; };
            or (op == 24) { irop = 6; };
            or (op == 25) { irop = 7; };
            or (op == 26) { irop = 8; };
            or (op == 27) { irop = 9; };
            ls_bit64 newv = ls_ir_new_vreg:ib,fid:ib.current_func;
            ls_ir_emit_binary:ib,fid:ib.current_func,op:irop,dst:newv,src1:target,src2:rhs;
            ls_ir_emit_mov:ib,fid:ib.current_func,dst:target,src1:newv;
            return 0;
        };

        // ★ 2026-12-17（对齐 C 版 build_assign 6043-6050）：f32 变量赋 f64 值须窄化
        //   cvtsd2ss。修复前直接 MOV 把 8 字节 double 位模式写进 4 字节 f32 槽 →
        //   下一轮 movd 取低 32 位 = 0（ls_f64_to_str 的 10^prec 循环 scale 变 0 → 输出 0.00）。
        ls_bit64 av_t_is_float = vreg_get_float:ib,fid:ib.current_func,vreg:target;
        ls_bit64 av_r_is_float = vreg_get_float:ib,fid:ib.current_func,vreg:rhs;
        ls_bit64 av_t_bits = vreg_get_float_bits:ib,fid:ib.current_func,vreg:target;
        ls_bit64 av_r_bits = vreg_get_float_bits:ib,fid:ib.current_func,vreg:rhs;
        or (av_t_is_float == 1 && av_r_is_float == 1 && av_t_bits == 32 && av_r_bits != 32) {
            ls_ir_emit_f64_to_f32:ib,fid:ib.current_func,dst:target,src1:rhs;
        };
        or (!(av_t_is_float == 1 && av_r_is_float == 1 && av_t_bits == 32 && av_r_bits != 32)) {
            ls_ir_emit_mov:ib,fid:ib.current_func,dst:target,src1:rhs;
        };
        // ★ 2026-12-16：整体赋值 `a = ...` → 柔性数组视为已绑定（防再隐式申领）
        ls_bit64 avidx4 = var_lookup_idx:ib,name_ptr:name_ptr,name_len:name_len;
        or (avidx4 != VAR_NOT_FOUND) {
            ls_bit64 *vhh4[] = ib.var_has_header;
            ls_bit64 *vfb4[] = ib.var_flex_bound;
            or (vhh4[avidx4] == 1) { vfb4[avidx4] = 1; };
        };
        return 0;
    };

        // S5.3 第二批：lhs 是 member / subscript / deref
    or ((get_ast_kind:p,id:lhs_id) == 19) {
        // ★ 2026-12-16：改用 build_member_addr（同时支持 p.x / (*p).x / 全局结构体）
        ls_bit64_symbol ma_addr = build_member_addr:ib,ast_id:lhs_id;
        or (ma_addr < 0) {
            ib.status = ib.status | IB_ERR_BUILD_ASSIGN;
            return 0 - 1;
        };
        ls_ir_emit_store:ib,fid:ib.current_func,addr:ma_addr,val:rhs;
        return 0;
    };

    or ((get_ast_kind:p,id:lhs_id) == 22) {
        // arr[i] = rhs：addr = base + i*8; STORE(addr, rhs)
        ls_bit64 arr_id = get_ast_child1:p,id:lhs_id;
        ls_bit64 idx_id = get_ast_child2:p,id:lhs_id;
        // 结构体数组字段：p.coords[i] = rhs —— base 是 MEMBER(19)
        or (arr_id != 0 && (get_ast_kind:p,id:arr_id) == 19) {
            ls_bit64_symbol sm_addr = build_subscript_member:ib,ast_id:lhs_id,addr_only:1;
            or (sm_addr < 0) { return 0 - 1; };
            ls_bit64 smw = member_elem_width:ib,ast_id:lhs_id;
            ls_ir_emit_store_width:ib,fid:ib.current_func,addr:sm_addr,val:rhs,w:smw;
            return 0;
        };
        // 多维数组：m[1][2] = rhs —— base 是 SUBSCRIPT(22)
        or (arr_id != 0 && (get_ast_kind:p,id:arr_id) == 22) {
            // 剥到最内层，判断是普通数组(ident)还是结构体字段(member)
            ls_bit64 inner = arr_id;
            loop (; ; ; ;) {
                ls_bit64 ic1 = get_ast_child1:p,id:inner;
                or ((get_ast_kind:p,id:ic1) == 22) { inner = ic1; };
                or ((get_ast_kind:p,id:ic1) != 22) { loopStop; };
            };
            ls_bit64 innermost = get_ast_child1:p,id:inner;
            ls_bit64 ik = get_ast_kind:p,id:innermost;
            or (ik == 19) {
                // 结构体字段多维数组
                ls_bit64_symbol smd_addr = build_subscript_member:ib,ast_id:lhs_id,addr_only:1;
                or (smd_addr < 0) { return 0 - 1; };
                ls_bit64 smdw = member_elem_width:ib,ast_id:lhs_id;
                ls_ir_emit_store_width:ib,fid:ib.current_func,addr:smd_addr,val:rhs,w:smdw;
                return 0;
            };
            ls_bit64_symbol md_addr = build_subscript:ib,ast_id:lhs_id,addr_only:1;
            or (md_addr < 0) { return 0 - 1; };
            ls_ir_emit_store:ib,fid:ib.current_func,addr:md_addr,val:rhs;
            return 0;
        };
        or (arr_id == 0 || (get_ast_kind:p,id:arr_id) != 26) {
            ib.status = ib.status | IB_ERR_BUILD_ASSIGN;
            return 0 - 1;
        };
        ls_bit64 arr_name_ptr = get_ast_name_ptr:p,id:arr_id;
        ls_bit64_size arr_name_len = get_ast_name_len:p,id:arr_id;
        ls_bit64 vidxd7916 = var_lookup_idx:ib,name_ptr:arr_name_ptr,name_len:arr_name_len;
        or (vidxd7916 == VAR_NOT_FOUND) {
            // ★ 2026-12-09：全局数组赋值 g_gc_off[i] = rhs —— 走 build_subscript(addr_only)
            ls_bit64 gaid2 = gvar_lookup:ib,name_ptr:arr_name_ptr,name_len:arr_name_len;
            or (gaid2 != VAR_NOT_FOUND) {
                ls_bit64_symbol ga_addr = build_subscript:ib,ast_id:lhs_id,addr_only:1;
                or (ga_addr == 0 - 1) { return 0 - 1; };
                ls_ir_emit_store:ib,fid:ib.current_func,addr:ga_addr,val:rhs;
                return 0;
            };
            ib.status = ib.status | IB_ERR_BUILD_LOOKUP;
            return 0 - 1;
        };
        ls_bit64 *vvr2[] = ib.var_vreg;
        ls_bit64 base_vregd7922 = vvr2[vidxd7916];

        ls_bit64_symbol idx_v = build_expr:ib,ast_id:idx_id;
        or (idx_v < 0) {
            return 0 - 1; 
        };
        ls_bit64 *vew4[] = ib.var_elem_w;
        ls_bit64 _aew4 = vew4[vidxd7916];
        or (_aew4 == 0) { _aew4 = 8; };
        // ★ 2026-12-16：柔性数组隐式申领（对齐 C 版 flex_implicit_bind）
        base_vregd7922 = flex_implicit_bind:ib,vidx:vidxd7916,base_vreg:base_vregd7922,idx_v:idx_v,elem_w:_aew4;
        ls_bit64 eight = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:eight,imm_val:_aew4;
        ls_bit64 off_v = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_binary:ib,fid:ib.current_func,op:7,dst:off_v,src1:idx_v,src2:eight;
        ls_bit64 addr_vd7932 = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_binary:ib,fid:ib.current_func,op:5,dst:addr_vd7932,src1:base_vregd7922,src2:off_v;
        ls_ir_emit_store_width:ib,fid:ib.current_func,addr:addr_vd7932,val:rhs,w:_aew4;
        return 0;
    };

    or ((get_ast_kind:p,id:lhs_id) == 21) {
        // *p = rhs：ptr = build_expr(operand); STORE(ptr, rhs)
        ls_bit64 operand_id = get_ast_child1:p,id:lhs_id;
        ls_bit64_symbol ptr_v = build_expr:ib,ast_id:operand_id;
        or (ptr_v < 0) { return 0 - 1; };
        ls_ir_emit_store:ib,fid:ib.current_func,addr:ptr_v,val:rhs;
        return 0;
    };

    // 其他 lvalue（member / subscript / deref）S5.2 暂不支持
    ib.status = ib.status | IB_ERR_BUILD_ASSIGN;
    return 0 - 1;
}

// 返回
ls_bit64_symbol build_return:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 expr_id = get_ast_child1:p,id:ast_id;
    ls_bit64_symbol src = 0 - 1;
    or (expr_id != 0) {
        // ★ 2026-12-03（对齐 C build_return + build_auto_protocol_call）：
        //   return f(...) 且所有实参都无表达式（plain）→ 置 g_fsnap 让 build_call
        //   走「全实参快照」路径（区别于普通调用只快照变量）。
        or ((get_ast_kind:p,id:expr_id) == 25) {
            ls_bit64 allp = 1;
            ls_bit64 ac = ast_child_count:p,id:expr_id;
            ls_bit64 ai = 0;
            loop (; ai < ac ; ai = ai + 1 ;0;) {
                ls_bit64 a_id = ast_child:p,id:expr_id,i:ai;
                or (a_id != 0) {
                    ls_bit64 ak = get_ast_kind:p,id:a_id;
                    or (ak != 26 && ak != 27 && ak != 28
                        && ak != 30 && ak != 22
                        && ak != 19 && ak != 21
                        && ak != 33 && ak != 20) {
                        allp = 0;
                    };
                };
            };
            or (allp == 1) { g_fsnap[0] = 1; };
        };
        src = build_expr:ib,ast_id:expr_id;
        or (g_fsnap[0] == 1) { g_fsnap[0] = 0; };
    };

    // v2.0 @OutputEnsures 检查
    ls_bit64 fn_node = ib.current_func_node;
    or (fn_node != 0) {
        ls_bit64 frs_ens[] = p.func_req_start;
        ls_bit64 frc_ens[] = p.func_req_count;
        ls_bit64 rcp_ens[] = p.req_cond;
        ls_bit64 rip_ens[] = p.req_is_pre;
        ls_bit64 rit_ens[] = p.req_is_type_form;
        ls_bit64 rnp_ens[] = p.req_name_ptr;
        ls_bit64 rnl_ens[] = p.req_name_len;
        ls_bit64 ens_start = frs_ens[fn_node];
        ls_bit64 ens_cnt = frc_ens[fn_node];

        // 类型声明形态：把 return 表达式写入声明的返回变量
        ls_bit64 ei = 0;
        loop (; ei < ens_cnt ; ei = ei + 1 ;0;) {
            ls_bit64 req_idx = ens_start + ei;
            or (rip_ens[req_idx] == 0 && rit_ens[req_idx] == 1) {
                ls_bit64 dnp = rnp_ens[req_idx];
                ls_bit64 dnl = rnl_ens[req_idx];
                ls_bit64 vi = var_lookup_idx:ib,name_ptr:dnp,name_len:dnl;
                /* vi 用 VAR_NOT_FOUND 判空；src 是无符号 vreg，用 != 0-1 判错误哨兵 */
                or (vi != VAR_NOT_FOUND && src != 0 - 1) {
                    ls_bit64 *vvr_ens[] = ib.var_vreg;
                    ls_bit64 dv = vvr_ens[vi];
                    /* 避免自赋值 MOV v = v（C 侧不发射） */
                    or (dv != src) {
                        ls_ir_emit_mov:ib,fid:ib.current_func,dst:dv,src1:src;
                    };
                };
            };
        };

        // 条件形态校验
        ei = 0;
        loop (; ei < ens_cnt ; ei = ei + 1 ;0;) {
            ls_bit64 req_idxd8021 = ens_start + ei;
            or (rip_ens[req_idxd8021] == 0 && rit_ens[req_idxd8021] == 0) {
                ls_bit64 cond_ast = rcp_ens[req_idxd8021];
                or (cond_ast != 0) {
                    ls_bit64_symbol cond_v = build_expr:ib,ast_id:cond_ast;
                    or (cond_v >= 0) {
                        ls_bit64 label_ok = ls_ir_new_label:ib,fid:ib.current_func;
                        ls_ir_emit_jump_if:ib,fid:ib.current_func,cond:cond_v,label:label_ok;

                        ls_bit64 zero = ls_ir_new_vreg:ib,fid:ib.current_func;
                        ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:zero,imm_val:0;
                        ls_ir_emit_ret:ib,fid:ib.current_func,src:zero;

                        ls_ir_emit_label:ib,fid:ib.current_func,label:label_ok;
                    };
                };
            };
        };
    };

    ls_ir_emit_ret:ib,fid:ib.current_func,src:src;
    return 0;
}

// if / else
ls_bit64_symbol build_if:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 cond_id = get_ast_child1:p,id:ast_id;
    ls_bit64 then_id = get_ast_child2:p,id:ast_id;
    ls_bit64 else_id = get_ast_child3:p,id:ast_id;

    ls_bit64_symbol cond = build_expr:ib,ast_id:cond_id;
    or (cond < 0) { return 0 - 1; };

    ls_bit64 l_else = ls_ir_new_label:ib,fid:ib.current_func;
    ls_bit64 l_end  = ls_ir_new_label:ib,fid:ib.current_func;

    ls_ir_emit_jump_if_not:ib,fid:ib.current_func,cond:cond,label:l_else;
    or (then_id != 0) { build_stmt:ib,ast_id:then_id; };
    ls_ir_emit_jump:ib,fid:ib.current_func,label:l_end;
    ls_ir_emit_label:ib,fid:ib.current_func,label:l_else;
    or (else_id != 0) { build_stmt:ib,ast_id:else_id; };
    ls_ir_emit_label:ib,fid:ib.current_func,label:l_end;
    return 0;
}

// for
ls_bit64_symbol build_for:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 init_id = get_ast_child1:p,id:ast_id;
    ls_bit64 cond_id = get_ast_child2:p,id:ast_id;
    ls_bit64 step_id = get_ast_child3:p,id:ast_id;
    ls_bit64 body_id = get_ast_child4:p,id:ast_id;

    scope_push:ib;
    or (init_id != 0) { build_stmt:ib,ast_id:init_id; };

    ls_bit64 l_cond = ls_ir_new_label:ib,fid:ib.current_func;
    ls_bit64 l_body = ls_ir_new_label:ib,fid:ib.current_func;
    ls_bit64 l_end  = ls_ir_new_label:ib,fid:ib.current_func;

    // ============================================================
    // classify_for_extra（照 C 版 ir_builder.c）
    //   返回值：
    //     0 = 常量假（先判断后执行）
    //     1 = 常量真（先执行后判断，do-while）
    //     2 = 变量（不支持）
    //     3 = 无 extra（先判断后执行）
    // ============================================================
    ls_bit64 extra_id = get_ast_child5:p,id:ast_id;   // 第 4 段表达式（Bug 1 修复：原来错取 ast_int）
    ls_bit64 extra_kind = 3;                          // 默认 = 无 extra
    or (extra_id != 0) {
        ls_bit64 ek = get_ast_kind:p,id:extra_id;
        or (ek == 27) {
            ls_bit64 ev = get_ast_int:p,id:extra_id;
            or (ev != 0) { extra_kind = 1; };   // 常量真
            or (ev == 0) { extra_kind = 0; };   // 常量假
        };
        or (ek == 26) {
            ls_bit64 en_ptr = get_ast_name_ptr:p,id:extra_id;
            ls_bit64_size en_len = get_ast_name_len:p,id:extra_id;
            ls_bit64 _lt = as_lit:"LS_TRUE";
            or ((str_eq:en_ptr,len:en_len,lit:_lt,lit_len:7) == 1)    { extra_kind = 1; };
            ls_bit64 _lt2 = as_lit:"LS_FALSE";
            or ((str_eq:en_ptr,len:en_len,lit:_lt2,lit_len:8) == 1)   { extra_kind = 0; };
            ls_bit64 _lt3 = as_lit:"LS_UNKNOWN";
            or ((str_eq:en_ptr,len:en_len,lit:_lt3,lit_len:10) == 1) { extra_kind = 1; };
            or (extra_kind == 3) { extra_kind = 2; };   // 普通变量，暂不支持
        };
        or (ek != 27 && ek != 26) { extra_kind = 2; };
    };

    // extra_kind == 2：变量 / 其它表达式，暂不支持
    or (extra_kind == 2) {
        ib.status = ib.status | IB_ERR_BUILD_STMT;
        return 0 - 1;
    };

    // 保存 loop_end_label 供 loopStop 使用
    ls_bit64 saved_loop_end = ib.loop_end_label;
    ib.loop_end_label = l_end;

    // extra_kind == 0 或 3：先判断后执行
    // extra_kind == 1：先执行后判断（do-while，不生成前置 JUMP）
    or (extra_kind != 1) {
        ls_ir_emit_jump:ib,fid:ib.current_func,label:l_cond;
    };

    // body
    ls_ir_emit_label:ib,fid:ib.current_func,label:l_body;
    or (body_id != 0) {
        scope_push:ib;
        build_stmt:ib,ast_id:body_id;
        scope_pop:ib;
    };

    // step
    or (step_id != 0) { build_stmt:ib,ast_id:step_id; };

    // cond
    ls_ir_emit_label:ib,fid:ib.current_func,label:l_cond;
    or (cond_id != 0) {
        ls_bit64_symbol cond = build_expr:ib,ast_id:cond_id;
        or (cond >= 0) {
            ls_ir_emit_jump_if:ib,fid:ib.current_func,cond:cond,label:l_body;
        };
    };
    or (cond_id == 0) {
        ls_ir_emit_jump:ib,fid:ib.current_func,label:l_body;
    };

    ls_ir_emit_label:ib,fid:ib.current_func,label:l_end;

    ib.loop_end_label = saved_loop_end;
    scope_pop:ib;
    return 0;
}

// or 链
ls_bit64_symbol build_or_chain:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;

    // S8.11：可分派的链走 switch 态（与 C 版 ir_builder.c 逐项对齐）
    ls_bit64 ch_flags = get_ast_flags:p,id:ast_id;
    or (ch_flags >= 256) {
        return build_or_chain_switch:ib,ast_id:ast_id;
    };

    ls_bit64 l_end = ls_ir_new_label:ib,fid:ib.current_func;

    ls_bit64 saved_or_end = ib.or_chain_end_label;
    ls_bit64 saved_next = ib.or_chain_next_label;
    ib.or_chain_end_label = l_end;

    ls_bit64 n = ast_child_count:p,id:ast_id;
    ls_bit64 i = 0;
    loop (; i < n ; i = i + 1 ;0;) {
        ls_bit64 branch = ast_child:p,id:ast_id,i:i;
        ls_bit64 cond_id = get_ast_child1:p,id:branch;
        ls_bit64 body_id = get_ast_child2:p,id:branch;

        ls_bit64_symbol cond = build_expr:ib,ast_id:cond_id;
        or (cond >= 0) {
            // ★ 2026-12-03 对齐 C：条件结果先快照，防后续赋值污染
            cond = snapshot_value:ib,v:cond;
            ls_bit64 l_next = ls_ir_new_label:ib,fid:ib.current_func;
            ls_bit64 saved_this_next = ib.or_chain_next_label;
            ib.or_chain_next_label = l_next;

            ls_ir_emit_jump_if_not:ib,fid:ib.current_func,cond:cond,label:l_next;
            or (body_id != 0) { build_stmt:ib,ast_id:body_id; };
            ls_ir_emit_jump:ib,fid:ib.current_func,label:l_end;
            ls_ir_emit_label:ib,fid:ib.current_func,label:l_next;

            ib.or_chain_next_label = saved_this_next;
        };
    };
    ls_ir_emit_label:ib,fid:ib.current_func,label:l_end;

    ib.or_chain_end_label = saved_or_end;
    ib.or_chain_next_label = saved_next;
    return 0;
}

// 十进制整数 → 缓冲区（返回长度）。用于 CASE 的比较常量文本。
ls_bit64 ir_sw_int_to_dec:(ls_bit64)buf,cap:(ls_bit64)cap,v:(ls_bit64)v{
    ls_bit64 *b[] = buf;
    // ⚠️ uv/nd/j 必须是有符号：ls_bit64 无符号，v < 0 恒 false、
    //    nd 会无限增长写爆 tmp[24]，j >= 0 恒真读出野指针。
    ls_bit64_symbol neg = 0;
    ls_bit64_symbol uv = v;
    or (uv < 0) { neg = 1; uv = 0 - uv; };

    ls_bit64 tmp[24];
    ls_bit64_symbol nd = 0;
    or (uv == 0) { tmp[0] = 48; nd = 1; };
    loop (; uv > 0 ; ; ;) {
        tmp[nd] = (uv % 10) + 48;
        uv = uv / 10;
        nd = nd + 1;
    };

    ls_bit64_symbol pos = 0;
    or (neg == 1) { b[0] = 45; pos = 1; };
    ls_bit64_symbol j = nd - 1;
    loop (; j >= 0 ; j = j - 1 ;0;) {
        b[pos] = tmp[j];
        pos = pos + 1;
    };
    b[pos] = 0;
    // pos 恒 >= 0，按无符号返回（连山不做有符号↔无符号隐式转换）
    ls_bit64 rlen = 0;
    or (pos >= 0) { rlen = pos; };
    return rlen;
}

// ============================================================
// S8.11：or 链 → switch 态（与 C 版 build_or_chain_switch 逐项对齐）
//
//   SWITCH v_x / CASE k,.L / ... / DEFAULT .L / END_SWITCH
//   LABEL arm0 ; body0 ; JUMP end
//   LABEL arm1 ; body1 ; JUMP end
//   LABEL rest          ← 没命中任何臂
//   LABEL end
//
// 「所有臂常量都相同」时只发射第 0 臂（分派永远只选中它）。
// ============================================================
ls_bit64_symbol build_or_chain_switch:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 l_end = ls_ir_new_label:ib,fid:ib.current_func;

    ls_bit64 n = ast_child_count:p,id:ast_id;

    // 全部臂常量相同 → 分派只会选中第 0 臂
    ls_bit64 all_same = 1;
    ls_bit64 b0 = ast_child:p,id:ast_id,i:0;
    ls_bit64 _b0c1 = get_ast_child1:p,id:b0;
    ls_bit64 c0 = get_ast_child2:p,id:_b0c1;
    ls_bit64 k0 = get_ast_int:p,id:c0;
    ls_bit64 i = 1;
    loop (; i < n ; ; ;) {
        ls_bit64 bi = ast_child:p,id:ast_id,i:i;
        ls_bit64 _bi1 = get_ast_child1:p,id:bi;
        ls_bit64 _bi2 = get_ast_child2:p,id:_bi1;
        ls_bit64 ki = get_ast_int:p,id:_bi2;
        or (ki != k0) { all_same = 0; i = n; };
        or (ki == k0) { i = i + 1; };
    };
    or (all_same == 1) { n = 1; };

    // 1. 被分派的值
    ls_bit64 b0b = ast_child:p,id:ast_id,i:0;
    ls_bit64 cond0 = get_ast_child1:p,id:b0b;
    ls_bit64 sel_id = get_ast_child1:p,id:cond0;
    ls_bit64_symbol sel = build_expr:ib,ast_id:sel_id;
    or (sel < 0) { return 0; };

    // 2. 每个臂的 body 入口标签
    ls_bit64 body_labels[64];
    i = 0;
    loop (; i < n ; i = i + 1 ;0;) {
        body_labels[i] = ls_ir_new_label:ib,fid:ib.current_func;
    };
    ls_bit64 l_rest = ls_ir_new_label:ib,fid:ib.current_func;

    // 3. 分派头
    ls_bit64 sw_idx = ls_ir_emit:ib,fid:ib.current_func,op:43;
    IrInstSoA *is = ib.insts;
    ls_bit64 *src1_arr[] = is.src1;
    src1_arr[sw_idx] = sel;

    i = 0;
    loop (; i < n ; i = i + 1 ;0;) {
        ls_bit64 bid8296 = ast_child:p,id:ast_id,i:i;
        ls_bit64 _bi1d8297 = get_ast_child1:p,id:bid8296;
        ls_bit64 _bi2d8298 = get_ast_child2:p,id:_bi1d8297;
        ls_bit64 kid8299 = get_ast_int:p,id:_bi2d8298;
        ls_bit64 case_idx = ls_ir_emit:ib,fid:ib.current_func,op:44;
        ls_bit64 *imm_arr[] = is.imm;
        ls_bit64 *lp_arr[] = is.label_ptr;
        ls_bit64 *ll_arr[] = is.label_len;
        imm_arr[case_idx] = body_labels[i];
        ls_mem *buf = ls_alloc:32;
        ls_bit64 *bp[] = buf;
        ls_bit64 _bpv = bp;
        ls_bit64 len = ir_sw_int_to_dec:_bpv,cap:32,v:kid8299;
        lp_arr[case_idx] = buf;
        ll_arr[case_idx] = len;
    };

    ls_bit64 def_idx = ls_ir_emit:ib,fid:ib.current_func,op:45;
    ls_bit64 *imm_arr2[] = is.imm;
    imm_arr2[def_idx] = l_rest;
    ls_ir_emit:ib,fid:ib.current_func,op:46;

    // 4. 各臂 body
    ls_bit64 saved_or_end = ib.or_chain_end_label;
    ls_bit64 saved_next = ib.or_chain_next_label;
    ib.or_chain_end_label = l_end;

    i = 0;
    loop (; i < n ; i = i + 1 ;0;) {
        ls_bit64 bid8325 = ast_child:p,id:ast_id,i:i;
        ls_bit64 body_id = get_ast_child2:p,id:bid8325;
        ls_ir_emit_label:ib,fid:ib.current_func,label:body_labels[i];
        or (body_id != 0) { build_stmt:ib,ast_id:body_id; };
        ls_ir_emit_jump:ib,fid:ib.current_func,label:l_end;
    };

    // 5. 默认落点 + 结束
    ls_ir_emit_label:ib,fid:ib.current_func,label:l_rest;
    ls_ir_emit_label:ib,fid:ib.current_func,label:l_end;

    ib.or_chain_end_label = saved_or_end;
    ib.or_chain_next_label = saved_next;
    return 0;
}

// 语句分发
// ============================================================
// v3.1 三种契约：IR 构建（对齐 C 侧 ir_builder.c）
// ============================================================

// 单字节读（内存 → 整数）
ls_bit64 ir_ld1:(ls_bit64)p{
    ls_bit64 *b[] = p;
    ls_bit64 v = b[0];
    return v & 255;
}

// 单字节写（整数 → 内存）
ls_bit64 ir_st1:(ls_bit64)p,v:(ls_bit64)v{
    ls_bit64 tmp = v & 255;
    ls_bit64 sp = &tmp;
    ls_bit64 _d = p;
    ls_bit64 _s = sp;
    ls_bit64 _n = 1;
    ls_memcpy:_d,src:_s,n:_n;
    return 0;
}

// 谓词文本（诊断用）：返回 (ptr, len)，ptr 指向 ls_alloc 的缓冲
ls_bit64 cond_text_buf:(Parser*)p,n:(ls_bit64)n,out:(ls_bit64)out,cap:(ls_bit64)cap{
    or (n == 0 || cap <= 1) { return 0; };
    ls_bit64 k = get_ast_kind:p,id:n;

    or (k == 26) {
        ls_bit64 np = get_ast_name_ptr:p,id:n;
        ls_bit64 l = get_ast_name_len:p,id:n;
        ls_bit64 i = 0;
        loop (; i < l && i < cap - 1 ; i = i + 1 ;0;) {
            ls_bit64 _ch = ir_ld1:(np + i);
            ir_st1:(out + i),v:_ch;
        };
        ir_st1:(out + i),v:0;
        return i;
    };

    or (k == 27) {
        // 十进制（含负号）
        ls_bit64_symbol sv = get_ast_int:p,id:n;
        ls_bit64 w = 0;
        ls_bit64 neg = 0;
        or (sv < 0) { neg = 1; sv = 0 - sv; };
        ls_bit64 digs = 0;
        ls_bit64 tmp = sv;
        or (tmp == 0) { digs = 1; };
        loop (; tmp > 0 ; ; ;) { digs = digs + 1; tmp = tmp / 10; };
        or (neg == 1) { ir_st1:(out + w),v:45; w = w + 1; };   /* '-' */
        ls_bit64 d = digs;
        loop (; d > 0 ; d = d - 1 ;0;) {
            ls_bit64 pw = 1;
            ls_bit64 e = 1;
            loop (; e < d ; ; ;) { pw = pw * 10; e = e + 1; };
            ir_st1:(out + w),v:(48 + ((sv / pw) % 10));
            w = w + 1;
        };
        ir_st1:(out + w),v:0;
        return w;
    };

    or (k == 23) {
        ls_bit64 lb = ls_alloc:64;
        ls_bit64 rb = ls_alloc:64;
        ls_bit64 _c1 = get_ast_child1:p,id:n;
        ls_bit64 ll = cond_text_buf:p,n:_c1,out:lb,cap:64;
        ls_bit64 _c2 = get_ast_child2:p,id:n;
        ls_bit64 rl = cond_text_buf:p,n:_c2,out:rb,cap:64;

        ls_bit64 op = get_ast_op:p,id:n;
        ls_bit64 o1 = 63;
        ls_bit64 o2 = 0;
        or (op == 16) { o1 = 61; o2 = 61; };   /* == */
        or (op == 17) { o1 = 33; o2 = 61; };   /* != */
        or (op == 18) { o1 = 60; o2 = 0; };    /* <  */
        or (op == 19) { o1 = 62; o2 = 0; };    /* >  */
        or (op == 20) { o1 = 60; o2 = 61; };   /* <= */
        or (op == 21) { o1 = 62; o2 = 61; };   /* >= */

        ls_bit64 wd8425 = 0;
        ir_st1:(out + wd8425),v:40; wd8425 = wd8425 + 1;       /* '(' */
        ls_bit64 id8427 = 0;
        loop (; id8427 < ll ; ; ;) { ls_bit64 _ld = ir_ld1:(lb + id8427);
        ir_st1:(out + wd8425),v:_ld; wd8425 = wd8425 + 1; id8427 = id8427 + 1; };
        ir_st1:(out + wd8425),v:32; wd8425 = wd8425 + 1;       /* ' ' */
        ir_st1:(out + wd8425),v:o1; wd8425 = wd8425 + 1;
        or (o2 != 0) { ir_st1:(out + wd8425),v:o2; wd8425 = wd8425 + 1; };
        ir_st1:(out + wd8425),v:32; wd8425 = wd8425 + 1;
        id8427 = 0;
        loop (; id8427 < rl ; ; ;) { ls_bit64 _ldd8435 = ir_ld1:(rb + id8427);
        ir_st1:(out + wd8425),v:_ldd8435; wd8425 = wd8425 + 1; id8427 = id8427 + 1; };
        ir_st1:(out + wd8425),v:41; wd8425 = wd8425 + 1;       /* ')' */
        ir_st1:(out + wd8425),v:0;
        return wd8425;
    };

    // 其它：输出 "expr"
    ir_st1:out,v:101;
    ir_st1:(out + 1),v:120;
    ir_st1:(out + 2),v:112;
    ir_st1:(out + 3),v:114;
    ir_st1:(out + 4),v:0;
    return 4;
}

// 返回契约 return @(P);
//   ★ 爸爸 2026-11-11 19:26 定：条件成立返回被检查值（谓词 lhs），不成立返回 0
ls_bit64_symbol build_return_contract_ir:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 cond = get_ast_child1:p,id:ast_id;
    or (cond == 0) { return 0 - 1; };

    // 谓词文本（守卫失败时的报错消息用）
    ls_bit64 tb = ls_alloc:160;
    ls_bit64 tl = cond_text_buf:p,n:cond,out:tb,cap:160;

    // 1) 先求「成功时返回的值」= 谓词 lhs
    ls_bit64_symbol ret_v = 0 - 1;
    or ((get_ast_kind:p,id:cond) == 23) {
        ls_bit64 _rc1 = get_ast_child1:p,id:cond;
        ret_v = build_expr:ib,ast_id:_rc1;
    };
    or (ret_v < 0) {
        ret_v = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:ret_v,imm_val:1;
    };

    // 2) 求谓词
    ls_bit64_symbol cond_v = build_expr:ib,ast_id:cond;
    or (cond_v < 0) { return 0 - 1; };

    // 3) 失败时返回 0（imm = 0 的 vreg）
    ls_bit64 zero_v = ls_ir_new_vreg:ib,fid:ib.current_func;
    ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:zero_v,imm_val:0;
    ls_ir_emit_contract_check:ib,fid:ib.current_func,cond_v:cond_v,arg_v:0,fname_ptr:tb,fname_len:tl,cond_hash:zero_v;

    // 4) 返回
    ls_ir_emit_ret:ib,fid:ib.current_func,src:ret_v;
    return 0;
}

// 变量契约 T x = @(P)(E);
//   ★ 顺序铁律：alloc → scope_push → 求 E 写回 → 求 P → 守卫（失败 exit(1)）
ls_bit64_symbol build_var_contract_ir:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len{
    Parser *p = ib.p;
    ls_bit64 cond = get_ast_child1:p,id:ast_id;
    ls_bit64 init = get_ast_child2:p,id:ast_id;
    or (cond == 0) { return 0 - 1; };

    // 求初始值
    ls_bit64_symbol src = 0 - 1;
    or (init != 0) { src = build_expr:ib,ast_id:init; };
    or (src < 0) {
        src = ls_ir_new_vreg:ib,fid:ib.current_func;
        ls_ir_emit_mov_imm:ib,fid:ib.current_func,dst:src,imm_val:0;
    };

    // 谓词文本
    ls_bit64 tb = ls_alloc:160;
    ls_bit64 tl = cond_text_buf:p,n:cond,out:tb,cap:160;

    // 求谓词（此时变量已在 scope 里）
    ls_bit64_symbol cond_v = build_expr:ib,ast_id:cond;
    or (cond_v < 0) { return 0 - 1; };

    // 守卫：失败 exit(1)（imm 最高位置 1 = 负数标记，与 codegen 约定一致）
    ls_ir_emit_contract_check:ib,fid:ib.current_func,cond_v:cond_v,arg_v:src,fname_ptr:tb,fname_len:tl,cond_hash:(0 - 1);
    return src;
}

ls_bit64_symbol build_stmt:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0; };
    Parser *p = ib.p;
    ls_bit64 kind = get_ast_kind:p,id:ast_id;

    or (kind == 6)  { return build_block:ib,ast_id:ast_id; }
    or (kind == 4)  { return build_var_decl:ib,ast_id:ast_id; }
    or (kind == 12) { return build_assign:ib,ast_id:ast_id; }
    or (kind == 7)  { return build_return:ib,ast_id:ast_id; }
    or (kind == 8)  { return build_if:ib,ast_id:ast_id; }
    or (kind == 9)  { return build_for:ib,ast_id:ast_id; }
    or (kind == 10)  { return build_or_chain:ib,ast_id:ast_id; }
    or (kind == 13) {
        ls_bit64 e = get_ast_child1:p,id:ast_id;
        or (e != 0 && (get_ast_kind:p,id:e) == 12) {
            return build_assign:ib,ast_id:e;
        };
        build_expr:ib,ast_id:e;
        return 0;
    }
    or (kind == 35) { return build_return_contract_ir:ib,ast_id:ast_id; }
    or (kind == 36) {
        ls_bit64 nm = get_ast_name_ptr:p,id:ast_id;
        ls_bit64 nl = get_ast_name_len:p,id:ast_id;
        return build_var_contract_ir:ib,ast_id:ast_id,name_ptr:nm,name_len:nl;
    }
    or (kind == 14) {
        or (ib.loop_end_label >= 0 && ib.loop_end_label < 65535) {
            ls_ir_emit_jump:ib,fid:ib.current_func,label:ib.loop_end_label;
        };
        return 0;
    }
    or (kind == 15) {
        or (ib.or_chain_next_label >= 0 && ib.or_chain_next_label < 65535) {
            ls_ir_emit_jump:ib,fid:ib.current_func,label:ib.or_chain_next_label;
        };
        return 0;
    };
    return 0;
}

// 函数
// ============================================================
// ★ 2026-12-19（对齐 C 版 ls_ir_func_body_hash）：函数体指纹 FNV-1a 64
//   逐指令：op 1字节 + 规范化 dst/src1/src2（首次出现→序号）+ imm
//   （LABEL/JUMP/JUMP_IF/JUMP_IF_NOT/CASE/DEFAULT 的 imm 是标签号，同样规范化）
//   + label 文本（有→x^1 后逐字节；无→x^0xFF）。
//   vmap/lmap 用两个 1024 项小数组（ls_alloc 8192 字节；-1 表示未见）。
// ============================================================
ls_bit64 ir_fh_mix64:(ls_bit64)hin,vin:(ls_bit64)v{
    ls_bit64 hh = hin;
    ls_bit64 vv = v;
    ls_bit64 k = 0;
    loop (; k < 8 ; k = k + 1 ;0;) {
        hh = hh ^ (vv & 255);
        hh = hh * 1099511628211;
        vv = (vv >> 8) & 0x00FFFFFFFFFFFFFF;
    };
    return hh;
}

ls_bit64 ir_fh_map_vreg:(ls_bit64)mp,v:(ls_bit64)v,nextp:(ls_bit64)nextp{
    or (v == IR_SLOT_NONE) { return 0 - 1; };
    or (v >= 8192) { return v; };
    ls_bit64 *mpa[] = mp;
    ls_bit64 cur = mpa[v];
    or (cur == 0 - 1) {
        ls_bit64 *np[] = nextp;
        cur = np[0];
        mpa[v] = cur;
        np[0] = cur + 1;
    };
    return cur;
}

ls_bit64 ir_fh_map_label:(ls_bit64)mp,v:(ls_bit64)v,nextp:(ls_bit64)nextp{
    or (v == IR_SLOT_NONE) { return v; };
    or (v >= 1024) { return v; };
    ls_bit64 *mpa[] = mp;
    ls_bit64 cur = mpa[v];
    or (cur == 0 - 1) {
        ls_bit64 *np[] = nextp;
        cur = np[0];
        mpa[v] = cur;
        np[0] = cur + 1;
    };
    return cur;
}

ls_bit64 ir_func_body_hash:(IrBuilder*)ib,fid:(ls_bit64)fid{
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnh[] = fs.head;
    ls_bit64 head = fnh[fid];
    or (head == 0) { return 0; };

    // vmap 8192 项（同 C 版 IR_VREG_CAP，-1 哨兵）+ lmap 1024 项（同 C 版）
    ls_mem *vmm = ls_alloc:65536;
    ls_bit64 *vmap[] = vmm;
    ls_mem *lmm = ls_alloc:8192;
    ls_bit64 *lblmap[] = lmm;
    ls_bit64 negone = 0 - 1;
    ls_bit64 i = 0;
    loop (; i < 8192 ; i = i + 1 ;0;) {
        vmap[i] = negone;
    };
    ls_bit64 i2 = 0;
    loop (; i2 < 1024 ; i2 = i2 + 1 ;0;) {
        lblmap[i2] = negone;
    };
    ls_mem *nxtm = ls_alloc:16;
    ls_bit64 *nxtp[] = nxtm;

    ls_bit64 h = 14695981039346656037;
    IrInstSoA *is = ib.insts;
    ls_bit64 *op_arr[] = is.op;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *src2_arr[] = is.src2;
    ls_bit64 *imm_arr[] = is.imm;
    ls_bit64 *label_ptr_arr[] = is.label_ptr;
    ls_bit64 *label_len_arr[] = is.label_len;
    ls_bit64 *next_arr[] = is.next;

    ls_bit64 cur = head;
    loop (; cur != 0 ; ; ;) {
        ls_bit64 op = op_arr[cur];
        // op（1 字节）
        h = h ^ (op & 255);
        h = h * 1099511628211;
        // 规范化 vreg 操作数
        ls_bit64 nxt_addr = nxtm;
        ls_bit64 vnxt = nxt_addr + 8;
        ls_bit64 opd_v = dst_arr[cur];
        ls_bit64 op1_v = src1_arr[cur];
        ls_bit64 op2_v = src2_arr[cur];
        ls_bit64 vm_a = vmm;
        ls_bit64 nd = ir_fh_map_vreg:vm_a,v:opd_v,nextp:vnxt;
        ls_bit64 n1 = ir_fh_map_vreg:vm_a,v:op1_v,nextp:vnxt;
        ls_bit64 n2 = ir_fh_map_vreg:vm_a,v:op2_v,nextp:vnxt;
        h = ir_fh_mix64:h,vin:nd;
        h = ir_fh_mix64:h,vin:n1;
        h = ir_fh_mix64:h,vin:n2;
        // imm
        ls_bit64 im = imm_arr[cur];
        or (op == 35 || op == 36 || op == 37 || op == 38 || op == 44 || op == 45) {
            ls_bit64 lm_a = lmm;
            im = ir_fh_map_label:lm_a,v:im,nextp:vnxt;
        };
        h = ir_fh_mix64:h,vin:im;
        // label 文本
        h = h ^ 1;
        h = h * 1099511628211;
        ls_bit64 lp = label_ptr_arr[cur];
        ls_bit64 ll = label_len_arr[cur];
        or (lp != 0 && ll > 0) {
            ls_bit64 k = 0;
            loop (; k < ll ; k = k + 1 ;0;) {
                ls_bit64 lpk = lp + k;
                ls_bit64 ch = ls_plat_load1:lpk;
                h = h ^ (ch & 255);
                h = h * 1099511628211;
            };
        };
        or (lp == 0 || ll <= 0) {
            h = h ^ 255;
            h = h * 1099511628211;
        };
        cur = next_arr[cur];
    };
    return h;
}

ls_bit64_symbol build_func:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 name_ptr = get_ast_name_ptr:p,id:ast_id;
    ls_bit64_size name_len = get_ast_name_len:p,id:ast_id;
    ls_bit64 ret_type = get_ast_child3:p,id:ast_id;
    ls_bit64 body = get_ast_child2:p,id:ast_id;

    // 函数标志
    ls_bit64 flags = get_ast_flags:p,id:ast_id;
    or ((flags & 2) != 0) { return 0; };
    or ((flags & 4) != 0) { return 0; };
    /* ★ 2026-12-14（伪函数）：伪函数走独立编译路径 —— 本轮只产「空函数体」，
     *   不展开 body。后汇编伪函数（FALSE_FUNC_ASSEMBLER_*）的汇编文本后期由
     *   codegen 从 body 顺序读取落 .s（文本在 parser 阶段已校验）。 */
    or ((flags & AST_FLAG_FUNC_IS_FALSE_FUNC) != 0) {
        ls_bit64 n_params_ff = 0;
        ls_bit64 n_ff = ast_child_count:p,id:ast_id;
        ls_bit64 iff = 0;
        loop (; iff < n_ff ; iff = iff + 1 ;0;) {
            ls_bit64 cff = ast_child:p,id:ast_id,i:iff;
            or ((get_ast_kind:p,id:cff) == 5) { n_params_ff = n_params_ff + 1; };
        };
        ls_bit64 fid_ff = ir_func_create:ib,name_ptr:name_ptr,name_len:name_len,n_params:n_params_ff;
        or ((flags & AST_FLAG_FUNC_IS_OPEN) != 0) {
            IrFuncSoA *off_fs = ib.funcs;
            ls_bit64 *off_op[] = off_fs.is_open;
            off_op[fid_ff] = 1;
        };
        ls_bit64 is_void_ff = 0;
        or (ret_type != 0 && (get_ast_kind:p,id:ret_type) == 29) {
            ls_bit64 tnp_ff = get_ast_name_ptr:p,id:ret_type;
            ls_bit64 tnl_ff = get_ast_name_len:p,id:ret_type;
            ls_bit64 _lv1 = as_lit:"void";
            or ((str_eq:tnp_ff,len:tnl_ff,lit:_lv1,lit_len:4) == 1) { is_void_ff = 1; };
            ls_bit64 _lv2 = as_lit:"ls_void";
            or ((str_eq:tnp_ff,len:tnl_ff,lit:_lv2,lit_len:7) == 1) { is_void_ff = 1; };
        };
        or (is_void_ff == 0) {
            ls_bit64 zero_ff = ls_ir_new_vreg:ib,fid:fid_ff;
            ls_ir_emit_mov_imm:ib,fid:fid_ff,dst:zero_ff,imm_val:0;
        };
        ls_ir_emit_ret:ib,fid:fid_ff,src:(0 - 1);
        /* ★ 2026-12-14（后汇编伪函数）：若命中后汇编分支，把 body 里各段
         *   反引号汇编串按顺序拼成一整块文本，存进本函数的 asm_text_ptr/len，
         *   codegen 直接原样吐进 .s（对齐 C 版 IrFunc.asm_text）。
         *   文本总长已由 parser 算好存于 ast_int（每段 +1 个换行）。 */
        or ((flags & AST_FLAG_FUNC_IS_ASSEMBLER) != 0) {
            ls_bit64 ns2 = ast_child_count:p,id:body;
            // 先算总字节（各段 name_len + 每段 1 个 '\n'）
            ls_bit64 total = 0;
            ls_bit64 pj2 = 0;
            loop (; pj2 < ns2 ; pj2 = pj2 + 1 ;0;) {
                ls_bit64 ps2 = ast_child:p,id:body,i:pj2;
                or ((get_ast_kind:p,id:ps2) == AST_EXPR_STMT) { ps2 = get_ast_child1:p,id:ps2; };
                or ((get_ast_kind:p,id:ps2) == AST_STRING_LIT) {
                    total = total + (get_ast_name_len:p,id:ps2) + 1;
                };
            };
            ls_bit64 buflen = total + 1;
            ls_mem *ab = ls_alloc:buflen;
            ls_bit64 ab_addr = ab;
            ls_bit64 wpos = 0;
            ls_bit64 si2 = 0;
            loop (; si2 < ns2 ; si2 = si2 + 1 ;0;) {
                ls_bit64 s2 = ast_child:p,id:body,i:si2;
                or ((get_ast_kind:p,id:s2) == AST_EXPR_STMT) { s2 = get_ast_child1:p,id:s2; };
                or ((get_ast_kind:p,id:s2) == AST_STRING_LIT) {
                    ls_bit64 sp2 = get_ast_name_ptr:p,id:s2;
                    ls_bit64 sl2 = get_ast_name_len:p,id:s2;
                    ls_bit64 k2 = 0;
                    loop (; k2 < sl2 ; k2 = k2 + 1 ;0;) {
                        ls_bit64 ch2 = ls_char_at:sp2,i:k2;
                        ls_plat_store1:(ab_addr + wpos),v:ch2;
                        wpos = wpos + 1;
                    };
                    ls_plat_store1:(ab_addr + wpos),v:10;   // '\n'
                    wpos = wpos + 1;
                };
            };
            ls_plat_store1:(ab_addr + wpos),v:0;
            IrFuncSoA *fs_ff = ib.funcs;
            ls_bit64 *fnatp2[] = fs_ff.asm_text_ptr;
            ls_bit64 *fnatl2[] = fs_ff.asm_text_len;
            fnatp2[fid_ff] = ab_addr;
            fnatl2[fid_ff] = wpos;
        };
        // ★ 2026-12-20（对齐 C 版 ir_builder.c:7209）：把汇编函数体打包成 AsInst 数组
        //   （只识别+打包，不编码）。asm_prog_ptr/asm_prog_n 存回 IrFuncSoA 槽。
        or (body != 0) {
            ls_bit64 al_ob = ls_alloc:16;
            ls_bit64 al_rc = as_lower_block:p,ast_id:ast_id,out_buf:al_ob;
            or (al_rc == 0) {
                ls_bit64 *al_obp[] = al_ob;
                IrFuncSoA *al_fs = ib.funcs;
                ls_bit64 *al_pp[] = al_fs.asm_prog_ptr;
                ls_bit64 *al_nn[] = al_fs.asm_prog_n;
                al_pp[fid_ff] = al_obp[0];
                al_nn[fid_ff] = al_obp[1];
            };
        };
        // ★ 2026-12-19（对齐 C 版）：伪函数也要指纹 —— asm_text 逐字节 FNV-1a；
        //   无 asm_text → 空体哨兵 0xFFFFFFFFFFFFFFFF（非 0）。
        // ★ 2026-12-24（口径补全）：只有 asm_prog（指令伪函数写法，asm_text 恒空串）时
        //   ——按 asm_prog 的内容逐字段 FNV-1a（kind/name/n_args/每个操作数的
        //   kind+imm+sym+base+index+scale+disp+rip；**不含** line/col：那是位置信息）。
        //   否则汇编函数的 hash 恒落 -1 哨兵 → 与 asm_text 路线/指纹段不一致。
        IrFuncSoA *bhfs = ib.funcs;
        ls_bit64 *bhatp[] = bhfs.asm_text_ptr;
        ls_bit64 *bhatl[] = bhfs.asm_text_len;
        ls_bit64 *bharr[] = bhfs.body_hash;
        ls_bit64 h_ff = 0 - 1;
        or (bhatp[fid_ff] != 0 && bhatl[fid_ff] > 0) {
            h_ff = 14695981039346656037;
            ls_bit64 k3 = 0;
            loop (; k3 < bhatl[fid_ff] ; k3 = k3 + 1 ;0;) {
                ls_bit64 chp = bhatp[fid_ff] + k3;
                ls_bit64 ch3 = ls_plat_load1:chp;
                h_ff = h_ff ^ (ch3 & 255);
                h_ff = h_ff * 1099511628211;
            };
            or (h_ff == 0) { h_ff = 0 - 1; };
        } or (1) {
            IrFuncSoA *apfs = ib.funcs;
            ls_bit64 *ap_pp[] = apfs.asm_prog_ptr;
            ls_bit64 *ap_nn[] = apfs.asm_prog_n;
            or (ap_pp[fid_ff] != 0 && ap_nn[fid_ff] > 0) {
                h_ff = 14695981039346656037;
                ls_bit64 ai = 0;
                loop (; ai < ap_nn[fid_ff] ; ai = ai + 1 ;0;) {
                    ls_bit64 rec = ap_pp[fid_ff] + (ai * 368);
                    // 槽 0=kind 1=name_ptr 2=name_len 3=n_args（4/5 = line/col 不进哈希）
                    ls_bit64 kd = ls_plat_load64:(rec + 0);
                    h_ff = h_ff ^ (kd & 255);
                    h_ff = h_ff * 1099511628211;
                    ls_bit64 npl = ls_plat_load64:(rec + 16);
                    ls_bit64 npn = ls_plat_load64:(rec + 8);
                    ls_bit64 kb = 0;
                    loop (; kb < npl ; kb = kb + 1 ;0;) {
                        ls_bit64 cb = ls_plat_load1:(npn + kb);
                        h_ff = h_ff ^ (cb & 255);
                        h_ff = h_ff * 1099511628211;
                    };
                    h_ff = h_ff ^ (npl & 255);
                    h_ff = h_ff * 1099511628211;
                    ls_bit64 na = ls_plat_load64:(rec + 24);
                    h_ff = h_ff ^ (na & 255);
                    h_ff = h_ff * 1099511628211;
                    ls_bit64 ak = 0;
                    loop (; ak < 4 ; ak = ak + 1 ;0;) {
                        ls_bit64 opb = rec + ((6 + ak * 10) * 8);
                        ls_bit64 okd = ls_plat_load64:(opb + 0);
                        ls_bit64 oim = ls_plat_load64:(opb + 8);
                        h_ff = h_ff ^ (okd & 255);
                        h_ff = h_ff * 1099511628211;
                        // imm 按 8 个字节混入（小端）
                        ls_bit64 ib8 = 0;
                        loop (; ib8 < 8 ; ib8 = ib8 + 1 ;0;) {
                            ls_bit64 bb = (oim >> (ib8 * 8)) & 255;
                            h_ff = h_ff ^ bb;
                            h_ff = h_ff * 1099511628211;
                        };
                        ls_bit64 osl = ls_plat_load64:(opb + 24);
                        ls_bit64 osp = ls_plat_load64:(opb + 16);
                        ls_bit64 sb = 0;
                        loop (; sb < osl ; sb = sb + 1 ;0;) {
                            ls_bit64 cbs = ls_plat_load1:(osp + sb);
                            h_ff = h_ff ^ (cbs & 255);
                            h_ff = h_ff * 1099511628211;
                        };
                        // base/index/scale/disp（各 8 字节）
                        ls_bit64 mv = ls_plat_load64:(opb + 32);
                        ls_bit64 mv8 = 0;
                        loop (; mv8 < 8 ; mv8 = mv8 + 1 ;0;) {
                            ls_bit64 b2 = (mv >> (mv8 * 8)) & 255;
                            h_ff = h_ff ^ b2;
                            h_ff = h_ff * 1099511628211;
                        };
                        ls_bit64 mv2 = ls_plat_load64:(opb + 40);
                        ls_bit64 mv9 = 0;
                        loop (; mv9 < 8 ; mv9 = mv9 + 1 ;0;) {
                            ls_bit64 b3 = (mv2 >> (mv9 * 8)) & 255;
                            h_ff = h_ff ^ b3;
                            h_ff = h_ff * 1099511628211;
                        };
                        ls_bit64 mv3 = ls_plat_load64:(opb + 48);
                        ls_bit64 mv10 = 0;
                        loop (; mv10 < 8 ; mv10 = mv10 + 1 ;0;) {
                            ls_bit64 b4 = (mv3 >> (mv10 * 8)) & 255;
                            h_ff = h_ff ^ b4;
                            h_ff = h_ff * 1099511628211;
                        };
                        ls_bit64 mv4 = ls_plat_load64:(opb + 56);
                        ls_bit64 mv11 = 0;
                        loop (; mv11 < 8 ; mv11 = mv11 + 1 ;0;) {
                            ls_bit64 b5 = (mv4 >> (mv11 * 8)) & 255;
                            h_ff = h_ff ^ b5;
                            h_ff = h_ff * 1099511628211;
                        };
                        ls_bit64 orl = ls_plat_load64:(opb + 72);
                        ls_bit64 orp = ls_plat_load64:(opb + 64);
                        ls_bit64 rb = 0;
                        loop (; rb < orl ; rb = rb + 1 ;0;) {
                            ls_bit64 cbr = ls_plat_load1:(orp + rb);
                            h_ff = h_ff ^ (cbr & 255);
                            h_ff = h_ff * 1099511628211;
                        };
                    };
                };
                or (h_ff == 0) { h_ff = 0 - 1; };
            };
        };
        bharr[fid_ff] = h_ff;
        return 0;
    };

    ls_bit64 n_params = 0;
    ls_bit64 n = ast_child_count:p,id:ast_id;
    ls_bit64 i = 0;
    loop (; i < n ; i = i + 1 ;0;) {
        ls_bit64 c = ast_child:p,id:ast_id,i:i;
        or ((get_ast_kind:p,id:c) == 5) { n_params = n_params + 1; };
    };

    ls_bit64 fid = ir_func_create:ib,name_ptr:name_ptr,name_len:name_len,n_params:n_params;
    or ((flags & AST_FLAG_FUNC_IS_OPEN) != 0) {
        IrFuncSoA *ogfs = ib.funcs;
        ls_bit64 *ogop[] = ogfs.is_open;
        ogop[fid] = 1;
    };
    // ★ 2026-12-16：结构体返回值 —— 记 ret_struct_size（codegen ABI: ≤16 rax:rdx / >16 sret）
    ls_bit64 rtdepth = 0;
    or (ret_type != 0) { rtdepth = (get_ast_flags:p,id:ret_type) & AST_FLAG_TYPE_PTR_DEPTH_MASK; };
    or (ret_type != 0 && (get_ast_kind:p,id:ret_type) == 29 && rtdepth == 0) {
        ls_bit64 rtn_p = get_ast_name_ptr:p,id:ret_type;
        ls_bit64 rtn_l = get_ast_name_len:p,id:ret_type;
        SymTab *rst = ib.st;
        or (rst != 0) {
            ls_bit64_symbol rj = symtab_lookup_global:rst,name_ptr:rtn_p,name_len:rtn_l;
            or (rj < rst.n_syms) {
                ls_bit64 *rsk[] = rst.sym_kind;
                ls_bit64 *rsn[] = rst.sym_node;
                or (rsk[rj] == 4 && rsn[rj] != 0 && (get_ast_kind:p,id:rsn[rj]) == 16) {
                    ls_bit64 rsz = sizeof_struct:ib,struct_sym:rj,depth_guard:0;
                    or (rsz > 0) {
                        IrFuncSoA *rfs = ib.funcs;
                        ls_bit64 *rss[] = rfs.ret_struct_size;
                        rss[fid] = rsz;
                    };
                };
            };
        };
    };
    // ★ 2026-12-16（对齐 C 版 module §1.2.9）：模块构造器 = open ls_void f() 零参
    or ((flags & AST_FLAG_FUNC_IS_OPEN) != 0 && n_params == 0) {
        or (ret_type != 0 && (get_ast_kind:p,id:ret_type) == 29 && rtdepth == 0) {
            ls_bit64 ct_np = get_ast_name_ptr:p,id:ret_type;
            ls_bit64 ct_nl = get_ast_name_len:p,id:ret_type;
            ls_bit64 _lvo = as_lit:"ls_void";
            or (ct_nl == 7 && (str_eq:ct_np,len:7,lit:_lvo,lit_len:7) == 1) {
                IrFuncSoA *cfs = ib.funcs;
                ls_bit64 *cict[] = cfs.is_ctor;
                cict[fid] = 1;
            };
        };
    };
    ib.current_func = fid;
    ib.current_func_node = ast_id;
    ib.n_vars = 0;   // 每函数重置变量绑定表（对齐 C 每函数独立 VarScope；否则跨函数 vreg 编号碰撞致 var_is_alias 误判）
    // 每个函数独立一份 alias 白名单（对齐 C：alias 挂在 VarScope 上，按函数重建）
    ib.alias_n = 0;
    ib.n_alias_scopes = 0;

    // 函数 scope
    scope_push:ib;

    // 参数插 SymTab + var_map
    i = 0;
    loop (; i < n ; i = i + 1 ;0;) {
        ls_bit64 cd8592 = ast_child:p,id:ast_id,i:i;
        or ((get_ast_kind:p,id:cd8592) == 5) {
            ls_bit64 pname_ptr = get_ast_name_ptr:p,id:cd8592;
            ls_bit64_size pname_len = get_ast_name_len:p,id:cd8592;
            ls_bit64 ptype = get_ast_child1:p,id:cd8592;
            ls_bit64 pv = ls_ir_new_vreg:ib,fid:fid;
            ls_bit64 p_is_ptr = 0;
            or (ptype != 0 && (get_ast_kind:p,id:ptype) == 29) {
                ls_bit64 pf = get_ast_flags:p,id:ptype;
                or ((pf & 15) > 0){p_is_ptr = 1;};
                // ★ 浮点参数
                ls_bit64 tn_ptr = get_ast_name_ptr:p,id:ptype;
                ls_bit64_size tn_len = get_ast_name_len:p,id:ptype;
                ls_bit64 _lt = as_lit:"ls_bit1_bit8_bit23";
                ls_bit64 _lt2 = as_lit:"ls_bit1_bit11_bit52";
                ls_bit64 _lt3 = as_lit:"ls_bit64_bit64";
                or ((str_eq:tn_ptr,len:tn_len,lit:_lt,lit_len:18) == 1 || (str_eq:tn_ptr,len:tn_len,lit:_lt2,lit_len:19) == 1 || (str_eq:tn_ptr,len:tn_len,lit:_lt3,lit_len:14) == 1) {
                    vreg_set_float:ib,fid:fid,vreg:pv;
                };
            };
            ls_bit64 pidx = var_insert:ib,name_ptr:pname_ptr,name_len:pname_len,vreg:pv,is_pointer:p_is_ptr;
            ls_bit64 *vpm[] = ib.var_is_param;
            vpm[pidx] = 1;
            // ★ 2026-12-16：指针形参的元素宽度 (ls_bit32* p → p[i] 步长 4) + 记类型名
            or (ptype != 0 && (get_ast_kind:p,id:ptype) == 29) {
                ls_bit64 ptn_p = get_ast_name_ptr:p,id:ptype;
                ls_bit64 ptn_l = get_ast_name_len:p,id:ptype;
                var_set_type:ib,var_idx:pidx,type_ptr:ptn_p,type_len:ptn_l;
                or (p_is_ptr == 1) {
                    ls_bit64 pw = type_name_width:ptn_p,tl:ptn_l;
                    or (pw > 0) { var_set_elem_w:ib,var_idx:pidx,w:pw; };
                };
                // ★ 2026-12-16：多维数组形参 `(ls_bit64)a[2][3][4]` → 记维度
                ls_bit64 pnd = ast_get_n_dims:p,id:ptype;
                or (pnd > 0) {
                    ls_mem *pdd_m = ls_alloc:64;
                    ls_bit64 pdd[] = pdd_m;
                    ls_bit64 pdk = 0;
                    loop (; pdk < pnd ; pdk = pdk + 1 ;0;) {
                        pdd[pdk] = ast_get_array_dim:p,id:ptype,k:pdk;
                    };
                    ls_bit64 pdd_ptr = pdd_m;
                    var_set_array:ib,var_idx:pidx,n_dims:pnd,dims_ptr:pdd_ptr;
                    // ★ 数组形参的 elem_w 要按元素类型算（`ls_bit64` → 8）
                    ls_bit64 pw2 = type_name_width:ptn_p,tl:ptn_l;
                    or (pw2 > 0) { var_set_elem_w:ib,var_idx:pidx,w:pw2; };
                };
            };
            // 参数类型若是结构体 → 记 struct_sym（供 build_member 算偏移；对齐 C 版）
            or (ptype != 0 && (get_ast_kind:p,id:ptype) == 29) {
                ls_bit64 psn_ptr = get_ast_name_ptr:p,id:ptype;
                ls_bit64_size psn_len = get_ast_name_len:p,id:ptype;
                SymTab *pst = ib.st;
                or (pst != 0) {
                    ls_bit64_symbol psj = symtab_lookup_global:pst,name_ptr:psn_ptr,name_len:psn_len;
                    or (psj < pst.n_syms) {
                        ls_bit64 *psk[] = pst.sym_kind;
                        or (psk[psj] == 4) {
                            // ★ 2026-12-09 跨模块：优先用预计算字段布局判定结构体
                            ls_bit64 *ptnf[] = pst.sym_n_fields;
                            ls_bit64 pnf_pre = ptnf[psj];
                            ls_bit64 psn = 0;
                            ls_bit64 is_struct_param = 0;
                            or (pnf_pre > 0) {
                                is_struct_param = 1;
                            } or (1) {
                                ls_bit64 *psnode[] = pst.sym_node;
                                psn = psnode[psj];
                                or (psn != 0 && (get_ast_kind:p,id:psn) == 16) {
                                    is_struct_param = 1;
                                };
                            };
                            or (is_struct_param == 1) {
                                var_set_struct:ib,var_idx:pidx,struct_sym:psj;
                                // ★ struct 实体形参（非指针）= 值拷贝（对齐 C §4.11）：
                                //   形参 vreg 装的是「调用方传入的结构体块首地址」，
                                //   这里另开 struct_size 字节本地块，函数开头 COPY_N 进来，
                                //   再把变量绑定改成「装本地块首地址的 holder」槽。
                                or (p_is_ptr == 0) {
                                    ls_bit64 ssz = pnf_pre * 8;
                                    or (pnf_pre == 0 && psn != 0) {
                                        ls_bit64 snf = ast_child_count:p,id:psn;
                                        ls_bit64 sfi = 0;
                                        loop (; sfi < snf ; ; ;) {
                                            ls_bit64 sfld = ast_child:p,id:psn,i:sfi;
                                            or ((get_ast_kind:p,id:sfld) == 4) { ssz = ssz + 8; };
                                            sfi = sfi + 1;
                                        };
                                    };
                                    or (ssz > 0) {
                                        ls_bit64 local_block = ls_ir_new_vreg:ib,fid:fid;
                                        ls_ir_set_vreg_size:ib,fid:fid,vreg:local_block,size:ssz;
                                        ls_ir_emit_copy_n:ib,fid:fid,dst:local_block,src1:pv,bytes:ssz;
                                        ls_bit64 holder = ls_ir_new_vreg:ib,fid:fid;
                                        ls_ir_emit_addr:ib,fid:fid,dst:holder,src1:local_block;
                                        // 变量绑定改为 holder（存本地块首地址的槽）
                                        ls_bit64 *vvr2[] = ib.var_vreg;
                                        vvr2[pidx] = holder;
                                        ls_bit64 *vsb3[] = ib.var_struct_block;
                                        vsb3[pidx] = local_block;
                                    };
                                };
                            };
                        };
                    };
                };
            };
        };
    };

    // v3.1：不再自动补指针/结构体参数契约（对齐 C 侧：不自动补）



    // v3.1（2026-11-11 爸爸定）：@EnterMust / @OutputEnsures 声明方式整体删除，
    // 不再生成入口守卫变量 / 类型声明局部变量。

    // 函数体
    or (body != 0) { build_block:ib,ast_id:body; };

    // 末尾补 return
    ls_bit64 fn_tail_ptr = 0;
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnt[] = fs.tail;
    fn_tail_ptr = fnt[fid];

    ls_bit64 need_ret = 1;
    or (fn_tail_ptr != 0) {
        IrInstSoA *is = ib.insts;
        ls_bit64 *op_arr[] = is.op;
        or (op_arr[fn_tail_ptr] == 41) { need_ret = 0; };
    };
    or (need_ret == 1) {
        ls_bit64 is_void_ret = 0;
        or (ret_type != 0 && (get_ast_kind:p,id:ret_type) == 29) {
            ls_bit64 tn_ptrd8644 = get_ast_name_ptr:p,id:ret_type;
            ls_bit64 tn_lend8645 = get_ast_name_len:p,id:ret_type;
            ls_bit64 _lt4 = as_lit:"void";
            or ((str_eq:tn_ptrd8644,len:tn_lend8645,lit:_lt4,lit_len:4) == 1) { is_void_ret = 1; };
            ls_bit64 _lt5 = as_lit:"ls_void";
            or ((str_eq:tn_ptrd8644,len:tn_lend8645,lit:_lt5,lit_len:7) == 1) { is_void_ret = 1; };
        };
        or (is_void_ret == 0) {
            ls_bit64 zero = ls_ir_new_vreg:ib,fid:fid;
            ls_ir_emit_mov_imm:ib,fid:fid,dst:zero,imm_val:0;
        };
        ls_ir_emit_ret:ib,fid:fid,src:(0 - 1);
    };

    scope_pop:ib;
    ib.current_func = 65535;
    ib.current_func_node = 0;
    // ★ 2026-12-19（对齐 C 版）：函数体造完 → 算 body_hash（0 时给 1 兜底，0 留给「未计算」）
    ls_bit64 bh = ir_func_body_hash:ib,fid:fid;
    or (bh == 0) { bh = 1; };
    IrFuncSoA *bhs = ib.funcs;
    ls_bit64 *bhash_arr[] = bhs.body_hash;
    bhash_arr[fid] = bh;
    return 0;
}

// 模块
open ls_bit64_symbol build_module:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{

    Parser *p = ib.p;
    ls_bit64 name_ptr = get_ast_name_ptr:p,id:ast_id;
    ls_bit64_size name_len = get_ast_name_len:p,id:ast_id;

    ls_bit64 mid = ir_module_create:ib,name_ptr:name_ptr,name_len:name_len;

    // S5.3: 先扫所有类型声明，插 SymTab（全局 scope）
    symtab_push_scope:ib.st;

    ls_bit64 n = ast_child_count:p,id:ast_id;
    ls_bit64 i = 0;
    loop (; i < n ; i = i + 1 ;0;) {
        ls_bit64 decl = ast_child:p,id:ast_id,i:i;
        ls_bit64 dk = get_ast_kind:p,id:decl;
        or (dk == 16) {
            ls_bit64 dn_ptr = get_ast_name_ptr:p,id:decl;
            ls_bit64_size dn_len = get_ast_name_len:p,id:decl;
            ls_bit64 sdx = symtab_insert:ib.st,kind:4,name_ptr:dn_ptr,name_len:dn_len,node:decl,type_node:0,const_val:0,has_const:0;
            // ★ 2026-12-09 跨模块：IR 的 SymTab 也要预计算字段布局
            struct_compute_layout:ib.st,p:p,d:decl,sidx:sdx;
        };
        or (dk == 18) {
            ls_bit64 dn_ptrd8687 = get_ast_name_ptr:p,id:decl;
            ls_bit64 dn_lend8688 = get_ast_name_len:p,id:decl;
            symtab_insert:ib.st,kind:4,name_ptr:dn_ptrd8687,name_len:dn_lend8688,node:decl,type_node:0,const_val:0,has_const:0;
        };
        or (dk == 17) {
            ls_bit64 dn_ptrd8692 = get_ast_name_ptr:p,id:decl;
            ls_bit64 dn_lend8693 = get_ast_name_len:p,id:decl;
            symtab_insert:ib.st,kind:4,name_ptr:dn_ptrd8692,name_len:dn_lend8693,node:decl,type_node:0,const_val:0,has_const:0;
        };
        // 函数入表（build_call 查返回类型判断浮点 ABI 需要）
        or (dk == 3) {
            ls_bit64 fn_ptr = get_ast_name_ptr:p,id:decl;
            ls_bit64_size fn_len = get_ast_name_len:p,id:decl;
            symtab_insert:ib.st,kind:3,name_ptr:fn_ptr,name_len:fn_len,node:decl,type_node:0,const_val:0,has_const:0;
        };
        // 模块级 const：折叠成 SYM_CONST，供 build_ident 直接 MOV 立即数
        // （对齐 C 版：sema 填 symtab → build_ident 查 SYM_CONST 折叠）
        or (dk == 4) {
            ls_bit64 cfl = get_ast_flags:p,id:decl;
            or ((cfl & 1) == 1) {
                ls_bit64 cinit = get_ast_child2:p,id:decl;
                or (cinit != 0 && (get_ast_kind:p,id:cinit) == 27) {
                    ls_bit64 cv = get_ast_int:p,id:cinit;
                    ls_bit64 cn_ptr = get_ast_name_ptr:p,id:decl;
                    ls_bit64_size cn_len = get_ast_name_len:p,id:decl;
                    symtab_insert:ib.st,kind:5,name_ptr:cn_ptr,name_len:cn_len,node:decl,type_node:0,const_val:cv,has_const:1;
                };
            };
            // ★ 2026-12-08：模块级变量（全局，非 const 或初值非整型字面量）→ gvar 表 + SymTab(VAR)
            //   模块下面直接挂的 VAR_DECL = 全局变量。查类型判断浮点/指针，登记进 gvar。
            ls_bit64 gn_ptr = get_ast_name_ptr:p,id:decl;
            ls_bit64_size gn_len = get_ast_name_len:p,id:decl;
            ls_bit64 gtype = get_ast_child1:p,id:decl;
            ls_bit64 g_is_float = 0;
            ls_bit64 g_is_ptr = 0;
            ls_bit64 g_struct_sym = 0;
            // 计算该全局变量在 .bss 的字节数：数组=元素数×8，标量/指针=8
            //   ★ 2026-12-11：原 codegen 一律 .zero 8，导致模块级数组只分 8 字节 →
            //     g_gc_off[512] 之类越界写坏邻居全局（BUG2 根因）
            ls_bit64 g_bytes = 8;
            or (gtype != 0 && (get_ast_kind:p,id:gtype) == 29) {
                ls_bit64 gt_ptr = get_ast_name_ptr:p,id:gtype;
                ls_bit64_size gt_len = get_ast_name_len:p,id:gtype;
                ls_bit64 _gf1 = as_lit:"ls_bit1_bit8_bit23";
                ls_bit64 _gf2 = as_lit:"ls_bit1_bit11_bit52";
                or ((str_eq:gt_ptr,len:gt_len,lit:_gf1,lit_len:17) == 1 ||
                    (str_eq:gt_ptr,len:gt_len,lit:_gf2,lit_len:18) == 1) {
                    g_is_float = 1;
                };
                ls_bit64 gfl = get_ast_flags:p,id:gtype;
                or ((gfl & 15) > 0) { g_is_ptr = 1; };
                // 数组：ast_get_array_size 给元素数（>0）；动态数组(-1)/非数组(0) 按标量 8
                ls_bit64 g_asz = ast_get_array_size:p,id:gtype;
                or (g_asz > 0) { g_bytes = g_asz * 8; };
                // ★ 2026-12-15：结构体类型的全局变量 → 记 struct_sym（供 build_member 查字段偏移）
                //   g_bytes 取结构体总大小（SymTab 预计算布局表）；指针型 struct 不算
                ls_bit64 gfl2 = gfl & 15;
                or (gfl2 == 0) {
                    SymTab *gst = ib.st;
                    ls_bit64_symbol gsj = symtab_lookup_global:gst,name_ptr:gt_ptr,name_len:gt_len;
                    or (gsj < gst.n_syms) {
                        ls_bit64 *gsk[] = gst.sym_kind;
                        or (gsk[gsj] == 4) {
                            g_struct_sym = gsj + 1;
                            ls_bit64 *gssz[] = gst.sym_struct_size;
                            or (gssz[gsj] > 8) { g_bytes = gssz[gsj]; };
                        };
                    };
                };
            };
            ls_bit64 g_is_const = 0;
            or ((cfl & 1) == 1) { g_is_const = 1; };
            or (gtype != 0 && (get_ast_kind:p,id:gtype) == 29) {
                ls_bit64 gcf = get_ast_flags:p,id:gtype;
                or ((gcf & 16) > 0) { g_is_const = 1; };
            };
            ls_bit64 g_init = get_ast_child2:p,id:decl;
            or (g_is_const == 0 || g_init == 0 || (get_ast_kind:p,id:g_init) != 27) {
                ls_bit64 ggid = gvar_insert:ib,name_ptr:gn_ptr,name_len:gn_len,is_float:g_is_float,is_ptr:g_is_ptr,bytes:g_bytes;
                or (g_struct_sym != 0) { gvar_set_struct:ib,gid:ggid,struct_sym:(g_struct_sym - 1); };
                // ★ 2026-12-15：对标 C 版 has_init/init_val —— 整数字面量初值记进 gvar 表，
                //   codegen 据此在 __lsgdata 段发 .quad 初值（不是 .zero，否则初值全丢）
                or (g_init != 0 && (get_ast_kind:p,id:g_init) == 27 && g_is_float == 0 && g_bytes == 8) {
                    ls_bit64 ginit_v = get_ast_int:p,id:g_init;
                    gvar_set_init:ib,gid:ggid,val:ginit_v;
                };
                // ★ 2026-12-16：type_node 传 gtype（原来 0）—— build_ident 要靠它判全局数组
                symtab_insert:ib.st,kind:1,name_ptr:gn_ptr,name_len:gn_len,node:decl,type_node:gtype,const_val:0,has_const:0;
            };
        };
        // 枚举值：每个成员插成 SYM_CONST（对齐 sema 把 enum 成员折叠成字面量）
        or (dk == 17) {
            ls_bit64 nem = ast_child_count:p,id:decl;
            ls_bit64 emi = 0;
            loop (; emi < nem ; ; ;) {
                ls_bit64 em = ast_child:p,id:decl,i:emi;
                ls_bit64 emn_ptr = get_ast_name_ptr:p,id:em;
                ls_bit64_size emn_len = get_ast_name_len:p,id:em;
                ls_bit64 emv = get_ast_int:p,id:em;
                symtab_insert:ib.st,kind:5,name_ptr:emn_ptr,name_len:emn_len,node:em,type_node:0,const_val:emv,has_const:1;
                emi = emi + 1;
            };
        };
    };


    // 再 build_func
    i = 0;
    loop (; i < n ; i = i + 1 ;0;) {
        ls_bit64 decld8709 = ast_child:p,id:ast_id,i:i;
        or ((get_ast_kind:p,id:decld8709) == 3) {
            IrFuncSoA *fs_before = ib.funcs;
            ls_bit64 n_before = fs_before.n_funcs;
            build_func:ib,ast_id:decld8709;

            IrFuncSoA *fs_after = ib.funcs;
            ls_bit64 n_after = fs_after.n_funcs;
            or (n_after > n_before) {
                ls_ir_module_add_func:ib,mid:mid,fid:n_before;
            };
        };
    };

    // ★ 2026-12-09：与开头 symtab_push_scope 对称 pop。
    //   否则每个模块 build 后 cur_depth 累加，后续模块的 enum/const 符号
    //   落到 scope != 0，symtab_lookup_global（只查 scope 0）找不到 →
    //   import 多个模块后 TOK_/AST_ 枚举值跨模块不可见（IB_ERR_BUILD_IDENT）。
    symtab_pop_scope:ib.st;

    return mid;
}

// ============================================================
// S5.1.3: op 名表（43 项，逐项和 C 版 ir.c 的 op_names[] 对齐）
// 连山字符串 = ptr + len，所以拆 ptr / len 两个函数
// ============================================================

ls_bit64 ls_ir_op_name_ptr:(ls_bit64)op{
    or (op == 0)  { return "NOP"; }
    or (op == 1)  { return "MOV"; }
    or (op == 2)  { return "LOAD"; }
    or (op == 3)  { return "STORE"; }
    or (op == 4)  { return "ADDR"; }
    or (op == 5)  { return "ADD"; }
    or (op == 6)  { return "SUB"; }
    or (op == 7)  { return "MUL"; }
    or (op == 8)  { return "DIV"; }
    or (op == 9)  { return "MOD"; }
    or (op == 10) { return "NEG"; }
    or (op == 11) { return "MOV_F"; }
    or (op == 12) { return "ADD_F"; }
    or (op == 13) { return "SUB_F"; }
    or (op == 14) { return "MUL_F"; }
    or (op == 15) { return "DIV_F"; }
    or (op == 16) { return "F2I"; }
    or (op == 17) { return "CMP_EQ_F"; }
    or (op == 18) { return "CMP_NE_F"; }
    or (op == 19) { return "CMP_LT_F"; }
    or (op == 20) { return "CMP_GT_F"; }
    or (op == 21) { return "CMP_LE_F"; }
    or (op == 22) { return "CMP_GE_F"; }
    or (op == 23) { return "AND"; }
    or (op == 24) { return "OR"; }
    or (op == 25) { return "XOR"; }
    or (op == 26) { return "NOT"; }
    or (op == 27) { return "SHL"; }
    or (op == 28) { return "SHR"; }
    or (op == 29) { return "CMP_EQ"; }
    or (op == 30) { return "CMP_NE"; }
    or (op == 31) { return "CMP_LT"; }
    or (op == 32) { return "CMP_GT"; }
    or (op == 33) { return "CMP_LE"; }
    or (op == 34) { return "CMP_GE"; }
    or (op == 35) { return "LABEL"; }
    or (op == 36) { return "JUMP"; }
    or (op == 37) { return "JUMP_IF"; }
    or (op == 38) { return "JUMP_IF_NOT"; }
    or (op == 39) { return "PARAM"; }
    or (op == 40) { return "CALL"; }
    or (op == 41) { return "RET"; }
    or (op == 42) { return "STR"; }
    or (op == 43) { return "SWITCH"; }
    or (op == 44) { return "CASE"; }
    or (op == 45) { return "DEFAULT"; }
    or (op == 46) { return "END_SWITCH"; }
    or (op == 47) { return "GLOBAL"; }
    or (op == 48) { return "I2F"; }
    or (op == 49) { return "TRUNC"; }
    or (op == 50) { return "CONTRACT_CHECK"; }
    or (op == 52) { return "F32_TO_F64"; }
    or (op == 53) { return "F64_TO_F32"; }
    or (op == 54) { return "COPY_N"; }
    or (1){ return "UNKNOWN"; };
}

ls_bit64_size ls_ir_op_name_len:(ls_bit64)op{
    or (op == 0)  { return 3; }    // NOP
    or (op == 1)  { return 3; }    // MOV
    or (op == 2)  { return 4; }    // LOAD
    or (op == 3)  { return 5; }    // STORE
    or (op == 4)  { return 4; }    // ADDR
    or (op == 5)  { return 3; }    // ADD
    or (op == 6)  { return 3; }    // SUB
    or (op == 7)  { return 3; }    // MUL
    or (op == 8)  { return 3; }    // DIV
    or (op == 9)  { return 3; }    // MOD
    or (op == 10) { return 3; }    // NEG
    or (op == 11) { return 5; }    // MOV_F
    or (op == 12) { return 5; }    // ADD_F
    or (op == 13) { return 5; }    // SUB_F
    or (op == 14) { return 5; }    // MUL_F
    or (op == 15) { return 5; }    // DIV_F
    or (op == 16) { return 3; }    // F2I
    or (op == 17) { return 8; }    // CMP_EQ_F
    or (op == 18) { return 8; }    // CMP_NE_F
    or (op == 19) { return 8; }    // CMP_LT_F
    or (op == 20) { return 8; }    // CMP_GT_F
    or (op == 21) { return 8; }    // CMP_LE_F
    or (op == 22) { return 8; }    // CMP_GE_F
    or (op == 23) { return 3; }    // AND
    or (op == 24) { return 2; }    // OR
    or (op == 25) { return 3; }    // XOR
    or (op == 26) { return 3; }    // NOT
    or (op == 27) { return 3; }    // SHL
    or (op == 28) { return 3; }    // SHR
    or (op == 29) { return 6; }    // CMP_EQ
    or (op == 30) { return 6; }    // CMP_NE
    or (op == 31) { return 6; }    // CMP_LT
    or (op == 32) { return 6; }    // CMP_GT
    or (op == 33) { return 6; }    // CMP_LE
    or (op == 34) { return 6; }    // CMP_GE
    or (op == 35) { return 5; }    // LABEL
    or (op == 36) { return 4; }    // JUMP
    or (op == 37) { return 7; }    // JUMP_IF
    or (op == 38) { return 11; }   // JUMP_IF_NOT
    or (op == 39) { return 5; }    // PARAM
    or (op == 40) { return 4; }    // CALL
    or (op == 41) { return 3; }    // RET
    or (op == 42) { return 3; }    // STR
    or (op == 43) { return 6; }    // SWITCH
    or (op == 44) { return 4; }    // CASE
    or (op == 45) { return 7; }    // DEFAULT
    or (op == 46) { return 10; }   // END_SWITCH
    or (op == 47) { return 6; }    // GLOBAL
    or (op == 48) { return 3; }    // I2F
    or (op == 49) { return 5; }    // TRUNC
    or (op == 50) { return 14; }   // CONTRACT_CHECK
    or (op == 52) { return 10; }   // F32_TO_F64
    or (op == 53) { return 10; }   // F64_TO_F32
    or (op == 54) { return 6; }    // COPY_N
    or (1){ return 7; };           // UNKNOWN
}

// 输出 n 个空格（模拟 fprintf("%-12s") 的右填充）
ls_bit64 ls_ir_dump_pad:(ls_bit64)n{
    ls_bit64 i = 0;
    loop (; i < n ; i = i + 1 ;0;) {
        ls_emit_print_str:" ";
    };
    return 0;
}

// 输出整数（含负数，dst/src1/src2 可能是 -1）
ls_bit64 ls_ir_dump_int:(ls_bit64)x{
    or (x < 0) {
        ls_emit_print_str:"-";
        ls_print_int:(0 - x);
        return 0;
    };
    ls_print_int:x;
    return 0;
}

// 单条指令 dump（照 C 版 ls_ir_inst_dump + 补 default 分支）
ls_bit64 ls_ir_inst_dump:(IrBuilder*)ib,inst_idx:(ls_bit64)inst_idx{
    or (inst_idx == 0) { return 0; };

    IrInstSoA *is = ib.insts;
    ls_bit64 *op_arr[]        = is.op;
    ls_bit64 *dst_arr[]       = is.dst;
    ls_bit64 *src1_arr[]      = is.src1;
    ls_bit64 *src2_arr[]      = is.src2;
    ls_bit64 *imm_arr[]       = is.imm;
    ls_bit64 *label_ptr_arr[] = is.label_ptr;
    ls_bit64 *label_len_arr[] = is.label_len;

    ls_bit64 op       = op_arr[inst_idx];
    ls_bit64 dst      = dst_arr[inst_idx];
    // ⚠️ src1/src2 判「无」用 == BUILD_ERR（哨兵）；imm 不是哨兵（0 是合法立即数）
    ls_bit64 src1           = src1_arr[inst_idx];
    ls_bit64 src2           = src2_arr[inst_idx];
    // ⚠️ imm 保持 ls_bit64_symbol（不随 dst/src1/src2 改 ls_bit64）：
    // 1. imm 不是哨兵字段（ls_ir_inst_new 里 imm[idx] = 0，不是 BUILD_ERR）
    // 2. imm 存整数立即数，可能为负（MOV v, -1 的 imm = 2^64-1）。
    //    保持有符号，未来修 ls_ir_dump_int 时才能正确显示 -1。
    // 3. 本轮只换哨兵协议（0-1 → BUILD_ERR），不碰 imm 的 dump 显示语义。
    // ⚠️ 陷阱：不要因为 imm 是 ls_bit64_symbol 就写 or (imm < 0)。
    //    imm < 0 会把合法的 MOV v,-1 误判为「无 imm」，必须看 src2。
    ls_bit64_symbol imm  = imm_arr[inst_idx];
    ls_bit64 lbl_ptr  = label_ptr_arr[inst_idx];
    ls_bit64_size lbl_len  = label_len_arr[inst_idx];

    // "  %-12s"：2 空格 + op 名 + 右填充到 12
    ls_emit_print_str:"  ";
    ls_bit64 op_ptr = ls_ir_op_name_ptr:op;
    ls_bit64_size op_len = ls_ir_op_name_len:op;
    ls_print_str:op_ptr,len:op_len;
    or (op_len < 12) {
        ls_ir_dump_pad:(12 - op_len);
    };
    /* 名字 >= 12 字符时补一个空格，避免与后续内容粘连（CONTRACT_CHECK） */
    or (op_len >= 12) {
        ls_ir_dump_pad:1;
    };

    // ===== 按 op dump =====
    or (op == 50) {   // CONTRACT_CHECK：调用点契约守卫
        ls_emit_print_str:"v";
        ls_print_int:src2;
        ls_emit_print_str:" if proto ";
        ls_print_str:lbl_ptr,len:lbl_len;
        ls_emit_print_str:"(cond=v";
        ls_print_int:src1;
        ls_emit_print_str:")";
        ls_print_ln:;
        return 0;
    }
    or (op == 0) {    // NOP
        ls_emit_print_str:"发现空块，连山不推荐没有意义的空块 '{}' ";
    }
    or (op == 1) {    // MOV
        or (src1 != IR_SLOT_NONE) {
            ls_emit_print_str:"v";
            ls_ir_dump_int:dst;
            ls_emit_print_str:" = v";
            ls_ir_dump_int:src1;
        };
        or (src1 == IR_SLOT_NONE) {
            ls_emit_print_str:"v";
            ls_ir_dump_int:dst;
            ls_emit_print_str:" = ";
            ls_ir_dump_int:imm;
        };
    }
    or (op == 2) {    // LOAD
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = *v";
        ls_ir_dump_int:src1;
    }
    or (op == 3) {    // STORE
        ls_emit_print_str:"*v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = v";
        ls_ir_dump_int:src1;
    }
    or (op == 4) {    // ADDR
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = &v";
        ls_ir_dump_int:src1;
    }
    or (op == 54) {   // COPY_N：v%d <- v%d (imm bytes, src2=%d)
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" <- v";
        ls_ir_dump_int:src1;
        ls_emit_print_str:" (";
        ls_ir_dump_int:imm;
        ls_emit_print_str:" bytes, src2=";
        ls_ir_dump_int:src2;
        ls_emit_print_str:")";
    }
    or (op == 5) {    // ADD
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        or (src2 != IR_SLOT_NONE) {
            ls_emit_print_str:" = v";
            ls_ir_dump_int:src1;
            ls_emit_print_str:", v";
            ls_ir_dump_int:src2;
        };
        or (src2 == IR_SLOT_NONE) {
            ls_emit_print_str:" = v";
            ls_ir_dump_int:src1;
            ls_emit_print_str:" + ";
            ls_ir_dump_int:imm;
        };
    }
    or (op == 6) {    // SUB
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = v";
        ls_ir_dump_int:src1;
        ls_emit_print_str:", v";
        ls_ir_dump_int:src2;
    }
    or (op == 7) {    // MUL
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = v";
        ls_ir_dump_int:src1;
        ls_emit_print_str:", v";
        ls_ir_dump_int:src2;
    }
    or (op == 8) {    // DIV
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = v";
        ls_ir_dump_int:src1;
        ls_emit_print_str:", v";
        ls_ir_dump_int:src2;
    }
    or (op == 9) {    // MOD
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = v";
        ls_ir_dump_int:src1;
        ls_emit_print_str:", v";
        ls_ir_dump_int:src2;
    }
    or (op == 10) {   // NEG
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = -v";
        ls_ir_dump_int:src1;
    }
    // ===== 浮点（C 版走 default，S5.1.3 补）=====
    or (op == 11) {   // MOV_F
        or (src1 != IR_SLOT_NONE) {
            ls_emit_print_str:"v";
            ls_ir_dump_int:dst;
            ls_emit_print_str:" = v";
            ls_ir_dump_int:src1;
        };
        or (src1 == IR_SLOT_NONE) {
            ls_emit_print_str:"v";
            ls_ir_dump_int:dst;
            ls_emit_print_str:" = ";
            ls_print_str:lbl_ptr,len:lbl_len;
        };
    }
    or (op == 12) {   // ADD_F
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = v";
        ls_ir_dump_int:src1;
        ls_emit_print_str:", v";
        ls_ir_dump_int:src2;
    }
    or (op == 13) {   // SUB_F
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = v";
        ls_ir_dump_int:src1;
        ls_emit_print_str:", v";
        ls_ir_dump_int:src2;
    }
    or (op == 14) {   // MUL_F
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = v";
        ls_ir_dump_int:src1;
        ls_emit_print_str:", v";
        ls_ir_dump_int:src2;
    }
    or (op == 15) {   // DIV_F
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = v";
        ls_ir_dump_int:src1;
        ls_emit_print_str:", v";
        ls_ir_dump_int:src2;
    }
    or (op == 16) {   // F2I
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = (int)v";
        ls_ir_dump_int:src1;
    }
    or (op == 52) {   // F32_TO_F64
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = (double)v";
        ls_ir_dump_int:src1;
    }
    or (op == 53) {   // F64_TO_F32
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = (float)v";
        ls_ir_dump_int:src1;
    }
    or (op == 17) {   // CMP_EQ_F
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = v";
        ls_ir_dump_int:src1;
        ls_emit_print_str:", v";
        ls_ir_dump_int:src2;
    }
    or (op == 18) {   // CMP_NE_F
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = v";
        ls_ir_dump_int:src1;
        ls_emit_print_str:", v";
        ls_ir_dump_int:src2;
    }
    or (op == 19) {   // CMP_LT_F
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = v";
        ls_ir_dump_int:src1;
        ls_emit_print_str:", v";
        ls_ir_dump_int:src2;
    }
    or (op == 20) {   // CMP_GT_F
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = v";
        ls_ir_dump_int:src1;
        ls_emit_print_str:", v";
        ls_ir_dump_int:src2;
    }
    or (op == 21) {   // CMP_LE_F
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = v";
        ls_ir_dump_int:src1;
        ls_emit_print_str:", v";
        ls_ir_dump_int:src2;
    }
    or (op == 22) {   // CMP_GE_F
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = v";
        ls_ir_dump_int:src1;
        ls_emit_print_str:", v";
        ls_ir_dump_int:src2;
    }
    // ===== 位运算（C 版走 default，S5.1.3 补）=====
    or (op == 23) {   // AND
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = v";
        ls_ir_dump_int:src1;
        ls_emit_print_str:", v";
        ls_ir_dump_int:src2;
    }
    or (op == 24) {   // OR
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = v";
        ls_ir_dump_int:src1;
        ls_emit_print_str:", v";
        ls_ir_dump_int:src2;
    }
    or (op == 25) {   // XOR
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = v";
        ls_ir_dump_int:src1;
        ls_emit_print_str:", v";
        ls_ir_dump_int:src2;
    }
    or (op == 26) {   // NOT
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = ~v";
        ls_ir_dump_int:src1;
    }
    or (op == 27) {   // SHL
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = v";
        ls_ir_dump_int:src1;
        ls_emit_print_str:", v";
        ls_ir_dump_int:src2;
    }
    or (op == 28) {   // SHR
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = v";
        ls_ir_dump_int:src1;
        ls_emit_print_str:", v";
        ls_ir_dump_int:src2;
    }
    // ===== 比较 =====
    or (op == 29) {   // CMP_EQ
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = v";
        ls_ir_dump_int:src1;
        ls_emit_print_str:", v";
        ls_ir_dump_int:src2;
    }
    or (op == 30) {   // CMP_NE
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = v";
        ls_ir_dump_int:src1;
        ls_emit_print_str:", v";
        ls_ir_dump_int:src2;
    }
    or (op == 31) {   // CMP_LT
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = v";
        ls_ir_dump_int:src1;
        ls_emit_print_str:", v";
        ls_ir_dump_int:src2;
    }
    or (op == 32) {   // CMP_GT
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = v";
        ls_ir_dump_int:src1;
        ls_emit_print_str:", v";
        ls_ir_dump_int:src2;
    }
    or (op == 33) {   // CMP_LE
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = v";
        ls_ir_dump_int:src1;
        ls_emit_print_str:", v";
        ls_ir_dump_int:src2;
    }
    or (op == 34) {   // CMP_GE
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = v";
        ls_ir_dump_int:src1;
        ls_emit_print_str:", v";
        ls_ir_dump_int:src2;
    }
    // ===== 控制流 =====
    or (op == 35) {   // LABEL
        ls_emit_print_str:".L";
        ls_ir_dump_int:imm;
        ls_emit_print_str:":";
    }
    or (op == 36) {   // JUMP
        ls_emit_print_str:".L";
        ls_ir_dump_int:imm;
    }
    or (op == 37) {   // JUMP_IF
        ls_emit_print_str:"v";
        ls_ir_dump_int:src1;
        ls_emit_print_str:", .L";
        ls_ir_dump_int:imm;
    }
    or (op == 38) {   // JUMP_IF_NOT
        ls_emit_print_str:"!v";
        ls_ir_dump_int:src1;
        ls_emit_print_str:", .L";
        ls_ir_dump_int:imm;
    }
    // ===== 函数 =====
    or (op == 39) {   // PARAM
        ls_emit_print_str:"param[";
        ls_ir_dump_int:imm;
        ls_emit_print_str:"] = v";
        ls_ir_dump_int:src1;
    }
    or (op == 40) {   // CALL
        or (dst != IR_SLOT_NONE) {
            ls_emit_print_str:"v";
            ls_ir_dump_int:dst;
            ls_emit_print_str:" = call ";
            or (lbl_ptr != 0) {
                ls_print_str:lbl_ptr,len:lbl_len;
            };
            or (lbl_ptr == 0) {
                ls_emit_print_str:"?";
            };
        };
        or (dst == IR_SLOT_NONE) {
            ls_emit_print_str:"call ";
            or (lbl_ptr != 0) {
                ls_print_str:lbl_ptr,len:lbl_len;
            };
            or (lbl_ptr == 0) {
                ls_emit_print_str:"?";
            };
        };
    }
    or (op == 41) {   // RET
        or (src1 != IR_SLOT_NONE) {
            ls_emit_print_str:"v";
            ls_ir_dump_int:src1;
        };
        or (src1 == IR_SLOT_NONE) {
            ls_emit_print_str:"void";
        };
    }
    // ===== STR（C 版走 default，S5.1.3 补）=====
    or (op == 42) {   // STR
        ls_emit_print_str:"v";
        ls_ir_dump_int:dst;
        ls_emit_print_str:" = \"";
        or (lbl_ptr != 0 && lbl_len > 0) {
            ls_print_str:lbl_ptr,len:lbl_len;
        };
        ls_emit_print_str:"\"";
    }
    // ===== S8.11 or 链分派 =====
    or (op == 43) {   // SWITCH
        ls_emit_print_str:"v";
        ls_ir_dump_int:src1;
    }
    or (op == 44) {   // CASE：label 字段存比较常量，imm 存目标标签号
        ls_emit_print_str:"== ";
        or (lbl_ptr != 0 && lbl_len > 0) {
            ls_print_str:lbl_ptr,len:lbl_len;
        };
        ls_emit_print_str:", .L";
        ls_ir_dump_int:imm;
    }
    or (op == 45) {   // DEFAULT
        ls_emit_print_str:".L";
        ls_ir_dump_int:imm;
    }
    // END_SWITCH：C 版 dump 不打印任何操作数（2026-12-03 对齐）
    or (op == 46) {
        ls_print_ln:;
        return 0;
    };
    // 兜底（不该走到；COPY_N=54 已单独处理，排除之）
    or (op > 46 && op != 54) {
        ls_emit_print_str:"? (op=";
        ls_ir_dump_int:op;
        ls_emit_print_str:")";
    };

    ls_print_ln:;
    return 0;
}

// 单函数 dump（照 C 版 ls_ir_func_dump）
ls_bit64 ls_ir_func_dump:(IrBuilder*)ib,fid:(ls_bit64)fid{
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnp[]  = fs.name_ptr;
    ls_bit64 *fnl[]  = fs.name_len;
    ls_bit64 *fnp2[] = fs.n_params;
    ls_bit64 *fnv[]  = fs.next_vreg;
    ls_bit64 *fnlb[] = fs.next_label;
    ls_bit64 *fnh[]  = fs.head;

    // "func NAME (n_params=N, n_vregs=V, n_labels=L)\n"
    ls_emit_print_str:"func ";
    ls_print_str:fnp[fid],len:fnl[fid];
    ls_emit_print_str:" (n_params=";
    ls_ir_dump_int:fnp2[fid];
    ls_emit_print_str:", n_vregs=";
    ls_ir_dump_int:fnv[fid];
    ls_emit_print_str:", n_labels=";
    ls_ir_dump_int:fnlb[fid];
    ls_emit_print_str:")";
    ls_print_ln:;

    // 遍历 inst 链表
    IrInstSoA *is = ib.insts;
    ls_bit64 *next_arr[] = is.next;

    ls_bit64 cur = fnh[fid];
    loop (; cur != 0 ; ; ;) {
        ls_ir_inst_dump:ib,inst_idx:cur;
        cur = next_arr[cur];
    };

    ls_print_ln:;
    return 0;
}


// 整模块 dump（照 C 版 ls_ir_module_dump）
open ls_bit64 ls_ir_module_dump:(IrBuilder*)ib,mid:(ls_bit64)mid{
    IrModuleSoA *ms = ib.modules;
    ls_bit64 *mnp[] = ms.name_ptr;
    ls_bit64 *mnl[] = ms.name_len;
    ls_bit64 *mfs[] = ms.funcs_start;
    ls_bit64 *mfc[] = ms.funcs_count;

    // "module NAME (n_funcs=N)\n\n"
    ls_emit_print_str:"module ";
    ls_print_str:mnp[mid],len:mnl[mid];
    ls_emit_print_str:" (n_funcs=";
    ls_ir_dump_int:mfc[mid];
    ls_emit_print_str:")";
    ls_print_ln:;
    ls_print_ln:;

    // 遍历 func（funcs_start 到 funcs_start+count）
    ls_bit64 start = mfs[mid];
    ls_bit64 cnt   = mfc[mid];
    ls_bit64 i = 0;
    loop (; i < cnt ; i = i + 1 ;0;) {
        ls_ir_func_dump:ib,fid:(start + i);
    };
    return 0;
}



// ============================================================
// S5.1.4: 手工构造 43 条 inst（覆盖 IrOp 全部 op）
// 只在 --manual-ir 时调用
// ============================================================
ls_bit64 manual_ir_test:(){
    IrBuilder *ib = ir_builder_new:256;
    ls_bit64 _tmlit = as_lit:"test";
    ls_bit64 mid = ir_module_create:ib,name_ptr:_tmlit,name_len:4;
    ls_bit64 _mnlit = as_lit:"main";
    ls_bit64 fid = ir_func_create:ib,name_ptr:_mnlit,name_len:4,n_params:0;
    ls_ir_module_add_func:ib,mid:mid,fid:fid;

    ls_bit64 v0 = ls_ir_new_vreg:ib,fid:fid;
    ls_bit64 v1 = ls_ir_new_vreg:ib,fid:fid;
    ls_bit64 v2 = ls_ir_new_vreg:ib,fid:fid;
    ls_bit64 l0 = ls_ir_new_label:ib,fid:fid;
    ls_bit64 l1 = ls_ir_new_label:ib,fid:fid;

    // ===== 43 个 op 全覆盖（按 IrOp 数值 0..42）=====
    // 0  NOP
    ls_ir_emit_simple:ib,fid:fid,op:0;
    // 1  MOV (imm)
    ls_ir_emit_mov_imm:ib,fid:fid,dst:v0,imm_val:42;
    // 1  MOV (reg)
    ls_ir_emit_mov:ib,fid:fid,dst:v1,src1:v0;
    // 2  LOAD
    ls_ir_emit_load:ib,fid:fid,dst:v2,addr:v0;
    // 3  STORE
    ls_ir_emit_store:ib,fid:fid,addr:v0,val:v1;
    // 4  ADDR
    ls_ir_emit_addr:ib,fid:fid,dst:v2,src1:v0;
    // 5  ADD (reg, reg)
    ls_ir_emit_binary:ib,fid:fid,op:5,dst:v2,src1:v0,src2:v1;
    // 5  ADD (imm)
    ls_ir_emit_add_imm:ib,fid:fid,dst:v2,src1:v0,imm_val:8;
    // 6  SUB
    ls_ir_emit_binary:ib,fid:fid,op:6,dst:v2,src1:v0,src2:v1;
    // 7  MUL
    ls_ir_emit_binary:ib,fid:fid,op:7,dst:v2,src1:v0,src2:v1;
    // 8  DIV
    ls_ir_emit_binary:ib,fid:fid,op:8,dst:v2,src1:v0,src2:v1;
    // 9  MOD
    ls_ir_emit_binary:ib,fid:fid,op:9,dst:v2,src1:v0,src2:v1;
    // 10 NEG
    ls_ir_emit_unary:ib,fid:fid,op:10,dst:v2,src1:v0;
    // 11 MOV_F (reg)
    ls_ir_emit_float_mov:ib,fid:fid,dst:v2,src1:v0;
    // 11 MOV_F (const)
    ls_bit64 _sls9015 = as_lit:"3.14";
    ls_ir_emit_float_const:ib,fid:fid,dst:v2,text_ptr:_sls9015,text_len:4;
    // 12 ADD_F
    ls_ir_emit_float_binary:ib,fid:fid,op:12,dst:v2,src1:v0,src2:v1;
    // 13 SUB_F
    ls_ir_emit_float_binary:ib,fid:fid,op:13,dst:v2,src1:v0,src2:v1;
    // 14 MUL_F
    ls_ir_emit_float_binary:ib,fid:fid,op:14,dst:v2,src1:v0,src2:v1;
    // 15 DIV_F
    ls_ir_emit_float_binary:ib,fid:fid,op:15,dst:v2,src1:v0,src2:v1;
    // 16 F2I
    ls_ir_emit_float_to_int:ib,fid:fid,dst:v2,src1:v0;
    // 17 CMP_EQ_F
    ls_ir_emit_float_binary:ib,fid:fid,op:17,dst:v2,src1:v0,src2:v1;
    // 18 CMP_NE_F
    ls_ir_emit_float_binary:ib,fid:fid,op:18,dst:v2,src1:v0,src2:v1;
    // 19 CMP_LT_F
    ls_ir_emit_float_binary:ib,fid:fid,op:19,dst:v2,src1:v0,src2:v1;
    // 20 CMP_GT_F
    ls_ir_emit_float_binary:ib,fid:fid,op:20,dst:v2,src1:v0,src2:v1;
    // 21 CMP_LE_F
    ls_ir_emit_float_binary:ib,fid:fid,op:21,dst:v2,src1:v0,src2:v1;
    // 22 CMP_GE_F
    ls_ir_emit_float_binary:ib,fid:fid,op:22,dst:v2,src1:v0,src2:v1;
    // 23 AND
    ls_ir_emit_binary:ib,fid:fid,op:23,dst:v2,src1:v0,src2:v1;
    // 24 OR
    ls_ir_emit_binary:ib,fid:fid,op:24,dst:v2,src1:v0,src2:v1;
    // 25 XOR
    ls_ir_emit_binary:ib,fid:fid,op:25,dst:v2,src1:v0,src2:v1;
    // 26 NOT
    ls_ir_emit_unary:ib,fid:fid,op:26,dst:v2,src1:v0;
    // 27 SHL
    ls_ir_emit_binary:ib,fid:fid,op:27,dst:v2,src1:v0,src2:v1;
    // 28 SHR
    ls_ir_emit_binary:ib,fid:fid,op:28,dst:v2,src1:v0,src2:v1;
    // 29 CMP_EQ
    ls_ir_emit_binary:ib,fid:fid,op:29,dst:v2,src1:v0,src2:v1;
    // 30 CMP_NE
    ls_ir_emit_binary:ib,fid:fid,op:30,dst:v2,src1:v0,src2:v1;
    // 31 CMP_LT
    ls_ir_emit_binary:ib,fid:fid,op:31,dst:v2,src1:v0,src2:v1;
    // 32 CMP_GT
    ls_ir_emit_binary:ib,fid:fid,op:32,dst:v2,src1:v0,src2:v1;
    // 33 CMP_LE
    ls_ir_emit_binary:ib,fid:fid,op:33,dst:v2,src1:v0,src2:v1;
    // 34 CMP_GE
    ls_ir_emit_binary:ib,fid:fid,op:34,dst:v2,src1:v0,src2:v1;
    // 35 LABEL
    ls_ir_emit_label:ib,fid:fid,label:l0;
    // 36 JUMP
    ls_ir_emit_jump:ib,fid:fid,label:l1;
    // 37 JUMP_IF
    ls_ir_emit_jump_if:ib,fid:fid,cond:v0,label:l0;
    // 38 JUMP_IF_NOT
    ls_ir_emit_jump_if_not:ib,fid:fid,cond:v0,label:l1;
    // 39 PARAM
    ls_ir_emit_param:ib,fid:fid,idx_param:0,src:v0;
    // 40 CALL
    ls_bit64 _sls9073 = as_lit:"foo";
    ls_ir_emit_call:ib,fid:fid,dst:v2,fname_ptr:_sls9073,fname_len:3;
    // 41 RET (reg)
    ls_ir_emit_ret:ib,fid:fid,src:v0;
    // 41 RET (void)
    ls_ir_emit_ret:ib,fid:fid,src:(0 - 1);
    // 42 STR
    ls_bit64 _sls9079 = as_lit:"hello";
    ls_ir_emit_str:ib,fid:fid,dst:v2,str_ptr:_sls9079,str_len:5;

    // label l1 也 emit 一下（避免 l1 悬空）
    ls_ir_emit_label:ib,fid:fid,label:l1;

    ls_ir_module_dump:ib,mid:mid;
    return 0;
}

// ============================================================
// main
// ============================================================
// build_module 前置：把模块级 const 常量表达式折叠成 INT_LIT
//   对齐 sema 的 AST 折叠（C 版 --dump-ir 走 parse→sema→build，
//   sema 把 `open const A = 1 + 2;`、`A = B * 2;` 折成字面量),
//   连山版不跑 sema，故在 build 前就地折叠 decl 的 child2 初值。
//   - 纯字面量：不改（已在 parse 时是 INT_LIT）
//   - 一元 NEG / LNOT
//   - 二元算术 / 位 / 逻辑 / 比较（int 域）
//   - 标识符：查 const 表 gc_lookup
//   任一操作数不可折叠 → 放弃（保留原 AST，行为同未折叠）
// ============================================================
ls_bit64 fold_const_expr:(Parser*)p,node:(ls_bit64)node,ok:(ls_bit64*)ok{
    ok[0] = 0;
    or (node == 0) { return 0; };
    ls_bit64 k = get_ast_kind:p,id:node;
    // INT_LIT：直接返回
    or (k == 27) { ok[0] = 1; return get_ast_int:p,id:node; };
    // IDENT：查全局 const 表
    or (k == 26) {
        ls_bit64 np = get_ast_name_ptr:p,id:node;
        ls_bit64 nl = get_ast_name_len:p,id:node;
        ls_mem *gco = ls_alloc:8;
        ls_bit64 *gv[] = gco;
        or ((gc_lookup:np,name_len:nl,out_val:gv) == 1) { ok[0] = 1; return gv[0]; };
        return 0;
    };
    // 一元：NEG(6) / LNOT(15)
    or (k == 24) {
        ls_bit64 fe_op = get_ast_op:p,id:node;
        ls_bit64 c1 = get_ast_child1:p,id:node;
        ls_mem *cko = ls_alloc:8;
        ls_bit64 *cko2[] = cko;
        ls_bit64 cv = fold_const_expr:p,node:c1,ok:cko2;
        or (cko2[0] == 0) { return 0; };
        or (fe_op == 6) { ok[0] = 1; return 0 - cv; };
        or (fe_op == 15) { ok[0] = 1; or (cv == 0) { return 1; }; return 0; };
        return 0;
    };
    // 二元
    or (k == 23) {
        ls_bit64 fe_op2 = get_ast_op:p,id:node;
        ls_bit64 l = get_ast_child1:p,id:node;
        ls_bit64 r = get_ast_child2:p,id:node;
        ls_mem *ca = ls_alloc:8;
        ls_bit64 *cao[] = ca;
        ls_bit64 lv = fold_const_expr:p,node:l,ok:cao;
        or (cao[0] == 0) { return 0; };
        ls_mem *cb = ls_alloc:8;
        ls_bit64 *cbo[] = cb;
        ls_bit64 rv = fold_const_expr:p,node:r,ok:cbo;
        or (cbo[0] == 0) { return 0; };
        or (fe_op2 == 1)  { ok[0] = 1; return lv + rv; } // +
        or (fe_op2 == 2)  { ok[0] = 1; return lv - rv; } // -
        or (fe_op2 == 3)  { ok[0] = 1; return lv * rv; } // *
        or (fe_op2 == 4)  { or (rv == 0) { return 0; }; ok[0] = 1; return lv / rv; }
        or (fe_op2 == 5)  { or (rv == 0) { return 0; }; ok[0] = 1; return lv % rv; }
        or (fe_op2 == 7)  { ok[0] = 1; return lv & rv; }
        or (fe_op2 == 8)  { ok[0] = 1; return lv | rv; }
        or (fe_op2 == 9)  { ok[0] = 1; return lv ^ rv; }
        or (fe_op2 == 11) { ok[0] = 1; return lv << rv; }
        or (fe_op2 == 12) { ok[0] = 1; return lv >> rv; }
        // 逻辑 / 比较：结果 0/1
        or (fe_op2 == 13) { ok[0] = 1; or (lv != 0 && rv != 0) { return 1; }; return 0; }
        or (fe_op2 == 14) { ok[0] = 1; or (lv != 0 || rv != 0) { return 1; }; return 0; }
        or (fe_op2 == 16) { ok[0] = 1; or (lv == rv) { return 1; }; return 0; }
        or (fe_op2 == 17) { ok[0] = 1; or (lv != rv) { return 1; }; return 0; }
        or (fe_op2 == 18) { ok[0] = 1; or (lv < rv) { return 1; }; return 0; }
        or (fe_op2 == 19) { ok[0] = 1; or (lv > rv) { return 1; }; return 0; }
        or (fe_op2 == 20) { ok[0] = 1; or (lv <= rv) { return 1; }; return 0; }
        or (fe_op2 == 21) { ok[0] = 1; or (lv >= rv) { return 1; }; return 0; };
        return 0;
    };
    return 0;
}

// 对模块 AST 的所有模块级 const 声明就地折叠 + 同步全局 const 表
open ls_bit64 fold_module_consts:(Parser*)p,ast_id:(ls_bit64)ast_id{
    ls_bit64 n = ast_child_count:p,id:ast_id;
    ls_bit64 i = 0;
    loop (; i < n ; i = i + 1 ;0;) {
        ls_bit64 decl = ast_child:p,id:ast_id,i:i;
        or ((get_ast_kind:p,id:decl) == 4) {
            ls_bit64 cfl = get_ast_flags:p,id:decl;
            or ((cfl & 1) == 1) {
                ls_bit64 initv = get_ast_child2:p,id:decl;
                or (initv != 0 && (get_ast_kind:p,id:initv) != 27) {
                    ls_mem *cfo = ls_alloc:8;
                    ls_bit64 *cfo2[] = cfo;
                    ls_bit64 cv = fold_const_expr:p,node:initv,ok:cfo2;
                    or (cfo2[0] == 1) {
                        // 把 decl 的 child2 替换成新的 INT_LIT 节点（同 line/col）
                        ls_bit64 *lnr[] = p.ast_line;
                        ls_bit64 *clr[] = p.ast_col;
                        ls_bit64 ln = lnr[initv];
                        ls_bit64 cl = clr[initv];
                        ls_bit64 lit = ast_new:p,kind:27,line:ln,col:cl;
                        ast_set_int:p,id:lit,v:cv;
                        ast_set_child2:p,id:decl,c:lit;
                        // 同步全局 const 表（跨模块引用走 gc_lookup）
                        ls_bit64 cn_ptr = get_ast_name_ptr:p,id:decl;
                        ls_bit64_size cn_len = get_ast_name_len:p,id:decl;
                        gc_add:p,name_ptr:cn_ptr,name_len:cn_len,val:cv;
                    };
                };
            };
        };
    };
    return 0;
}

// ============================================================
// 复刻 C main.c report_module_error_source：parse error 的源码行 + ^ 指示
ls_bit64 ir_report_parse_err:(ls_bit64)path,path_len:(ls_bit64)path_len,line:(ls_bit64)line,col:(ls_bit64)col,msg:(ls_bit64)msg,msg_len:(ls_bit64)msg_len{
    ls_emit_print_str:"解析错误： ";
    ls_print_str:path,len:path_len;
    ls_emit_print_str:":";
    ls_print_int:line;
    ls_emit_print_str:":";
    ls_print_int:col;
    ls_emit_print_str:":";
    ls_emit_print_str:" ";
    ls_print_str:msg,len:msg_len;
    ls_print_ln:;
    ls_bit64_symbol fd = ls_open:path,flags:0,mode:0;
    or (fd < 0) { return 0; };
    ls_mem *sm = ls_alloc:65536;
    ls_bit64 smb = sm;
    ls_bit64 sn = ls_read:fd,buf:smb,len:65535;
    ls_close:fd;
    or (sn <= 0) { return 0; };
    ls_bit64 cur = 1;
    ls_bit64 st = 0;
    ls_bit64 ii = 0;
    loop (; ii < sn && cur < line ; ii = ii + 1 ;0;) {
        ls_bit64 cc = ls_char_at:smb,i:ii;
        or (cc == 10) { cur = cur + 1; st = ii + 1; };
    };
    or (cur != line) { return 0; };
    ls_bit64 en = st;
    loop (; en < sn ; en = en + 1 ;0;) {
        ls_bit64 cc2 = ls_char_at:smb,i:en;
        or (cc2 == 10) { loopStop; };
    };
    ls_emit_print_str:"    ";
    ls_print_str:(smb + st),len:(en - st);
    ls_print_ln:;
    ls_emit_print_str:"    ";
    ls_bit64 kk = 0;
    loop (; kk < col - 1 && st + kk < en ; kk = kk + 1 ;0;) {
        ls_bit64 sc = ls_char_at:smb,i:(st + kk);
        or (sc == 9) { ls_emit_print_str:"\t"; };
        or (sc != 9) { ls_emit_print_str:" "; };
    };
    ls_emit_print_str:"^";
    ls_print_ln:;
    return 0;
}

open ls_bit64 ir_run:(ls_bit64)argc,argv:(ls_bit64)argv{
    ls_arena_init:67108864;   // 64MB

    ls_bit64 path = ls_argv_at:argv,i:1;
    ls_bit64_size path_len = ls_strlen:path;

    // S5.2: --dump-ir <file>
    ls_bit64 _lt = as_lit:"--dump-ir";
    or (path_len == 9 && (str_eq:path,len:9,lit:_lt,lit_len:9) == 1) {
        ls_bit64 fpath = ls_argv_at:argv,i:2;
        ls_bit64_size fpath_len = ls_strlen:fpath;

        // 用 Loader 加载所有模块
        Loader *l = loader_new:;
        g_fsnap[0] = 0;   // 显式清零：模块级数组不保证零初始化，否则 build_call 快照被跳过
        collect_modules:l,path:fpath,path_len:fpath_len;

        // ===== 第一阶段：parse 全部模块 + 收集跨模块 open const =====
        ls_bit64 li = 0;
        loop (; li < l.n_mods ; li = li + 1 ;0;) {
            ls_bit64 mp[] = l.mod_paths;
            ls_bit64 ml[] = l.mod_path_lens;
            ls_bit64 mpath = mp[li];
            ls_bit64_size mpath_len = ml[li];

            ls_bit64_symbol fd = ls_open:mpath,flags:0,mode:0;
            or (fd < 0) {
                // DEBUG-OFF: ls_emit_print_str("error: cannot open file\n");
                return 1;
            };
            ls_mem *bm = ls_alloc:1048576;
            ls_bit64 buf = bm;
            ls_bit64 n = ls_read:fd,buf:buf,len:1048576;
            ls_close:fd;

            Parser *p = parser_new:buf,src_len:n,init_cap:256;
            sema_tokenize:p;
            ls_bit64 ast_id = parse_module:p;
            or (p.status != 0) {
            ls_bit64 _eml = p.err_msg_len;
                ir_report_parse_err:mpath,path_len:mpath_len,line:p.err_line,col:p.err_col,msg:p.err_msg_ptr,msg_len:_eml;
                return 1;
            };

            // 存 Parser + AST
            ls_bit64 ps[] = l.parsers;
            ls_bit64 ma[] = l.mod_asts;
            ps[li] = p;
            ma[li] = ast_id;

            // 折叠模块级 const 常量表达式（对齐 sema 的 AST 折叠，跨模块依赖按加载顺序）
            fold_module_consts:p,ast_id:ast_id;

            // 收集模块级 open const 到全局表（dk==4 且 flags&1 且 child2 是 INT_LIT）
            ls_bit64 nd = ast_child_count:p,id:ast_id;
            ls_bit64 di = 0;
            loop (; di < nd ; ; ;) {
                ls_bit64 decl = ast_child:p,id:ast_id,i:di;
                or ((get_ast_kind:p,id:decl) == 4) {
                    ls_bit64 dflags = get_ast_flags:p,id:decl;
                    or ((dflags & 1) == 1) {
                        ls_bit64 initv = get_ast_child2:p,id:decl;
                        or (initv != 0 && (get_ast_kind:p,id:initv) == 27) {
                            ls_bit64 cn_ptr = get_ast_name_ptr:p,id:decl;
                            ls_bit64_size cn_len = get_ast_name_len:p,id:decl;
                            ls_bit64 cnv = get_ast_int:p,id:initv;
                            gc_add:p,name_ptr:cn_ptr,name_len:cn_len,val:cnv;
                        };
                    };
                };
                // 收集结构体类型名（kind 16）→ 全局表，供判「结构体指针不进 alias」
                or ((get_ast_kind:p,id:decl) == 16) {
                    ls_bit64 sd_ptr = get_ast_name_ptr:p,id:decl;
                    ls_bit64_size sd_len = get_ast_name_len:p,id:decl;
                    st_add:sd_ptr,name_len:sd_len;
                };
                di = di + 1;
            };

        };

        // ===== 语义检查（对齐 C：--dump-ir 走 parse→sema→build）=====
        SymTab *cst = symtab_new:;
        Sema *cs = sema_new:cst;
        ls_bit64 sci = 0;
        loop (; sci < l.n_mods ; sci = sci + 1 ;0;) {
            ls_bit64 sps[] = l.parsers;
            ls_bit64 sma[] = l.mod_asts;
            Parser *sp = sps[sci];
            ls_bit64 sast = sma[sci];
            check_module:cs,p:sp,ast_id:sast;
            or (cs.n_errors > 0) {
                ls_bit64 spe[] = l.mod_paths;
                ls_bit64 spl[] = l.mod_path_lens;
                ls_bit64 sepath = spe[sci];
                ls_bit64 seplen = spl[sci];
                ls_bit64 ei = 0;
                loop (; ei < cs.n_errors ; ; ;) {
                    ls_bit64 el[]  = cs.err_line;
                    ls_bit64 ec[]  = cs.err_col;
                    ls_bit64 emp[] = cs.err_msg_ptr;
                    ls_bit64 eml[] = cs.err_msg_len;
                    ir_report_parse_err:sepath,path_len:seplen,line:el[ei],col:ec[ei],msg:emp[ei],msg_len:eml[ei];
                    ei = ei + 1;
                };
                return 1;
            };
        };

        // ===== 第二阶段：逐模块 build + dump =====
        li = 0;
        loop (; li < l.n_mods ; li = li + 1 ;0;) {
            ls_bit64 ps2[] = l.parsers;
            ls_bit64 ma2[] = l.mod_asts;
            Parser *p2 = ps2[li];
            ls_bit64 ast_id2 = ma2[li];

            // build
            IrBuilder *ib = ir_builder_new:256;
            ib.p = p2;
            SymTab *st = symtab_new:;
            ib.st = st;
            ls_bit64_symbol mid = build_module:ib,ast_id:ast_id2;

            or (ib.status != 0) {
                ls_emit_print_str:"错误：构建 IR 失败\n";
                return 1;
            };

            ls_ir_module_dump:ib,mid:mid;
        };
        return 0;
    };

    // --emit-asm 分支
    ls_bit64 _lt2 = as_lit:"--emit-asm";
    or (path_len == 10 && (str_eq:path,len:10,lit:_lt2,lit_len:10) == 1) {

        ls_bit64 fpathd9752 = ls_argv_at:argv,i:2;
        ls_bit64 fpath_lend9753 = ls_strlen:fpathd9752;

        // 读文件
        ls_bit64_symbol fdd9756 = ls_open:fpathd9752,flags:0,mode:0;
        // DEBUG-OFF: or (fdd9756 < 0) { ls_emit_print_str("error: cannot open file\n"); return 1; };
        ls_mem *bmd9758 = ls_alloc:1048576;
        ls_bit64 bufd9759 = bmd9758;
        ls_bit64 nd9760 = ls_read:fdd9756,buf:bufd9759,len:1048576;
        ls_close:fdd9756;

        // parse
        Parser *pd9764 = parser_new:bufd9759,src_len:nd9760,init_cap:256;
        tokenize:pd9764;
        ls_bit64 ast_idd9766 = parse_module:pd9764;
        or (pd9764.status != 0) { return 1; };

        // build IR
        IrBuilder *ibd9770 = ir_builder_new:256;
        // REMOVED (was dangling debug field access): ibd9770.pd9764 = pd9764;
        SymTab *std9772 = symtab_new:;
        // REMOVED (was dangling debug field access): ibd9770.std9772 = std9772;
        ls_bit64_symbol midd9774 = build_module:ibd9770,ast_id:ast_idd9766;
        or (ibd9770.status != 0) {
            // DEBUG-OFF: ls_emit_print_str("error: build IR failed\nd9760");
            return 1;
        };

        // S6.1 stub: 输出 .text + 函数名
        // DEBUG-OFF: ls_emit_print_str("    .text\nd9760");
        IrModuleSoA *ms = ibd9770.modules;
        ls_bit64 *mfs[] = ms.funcs_start;
        ls_bit64 *mfc[] = ms.funcs_count;
        ls_bit64 start = mfs[midd9774];
        ls_bit64 cnt = mfc[midd9774];
        IrFuncSoA *fs = ibd9770.funcs;
        ls_bit64 *fnp[] = fs.name_ptr;
        ls_bit64 *fnl[] = fs.name_len;
        ls_bit64 i = 0;
        loop (; i < cnt ; i = i + 1 ;0;) {
            ls_bit64 fid = start + i;
            // DEBUG-OFF: ls_emit_print_str("# func ");
            ls_print_str:fnp[fid],len:fnl[fid];
            // DEBUG-OFF: ls_emit_print_str("\nd9760");
        };
        return 0;
    };


    // 原有：parse + dump_ast
    Loader *ld9807 = loader_new:;
    collect_modules:ld9807,path:path,path_len:path_len;
    parse_and_dump:ld9807;
    return 0;

}

