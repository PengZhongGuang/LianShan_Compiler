// ============================================================
// sema.ls —— 自举编译器第 3 层：语义分析
//   遍历 AST 做语义检查，维护 SymTab（线性 SoA，无哈希）。
//   提供 check_module（检查入口）与 dump_sema（语义信息输出）。
// ============================================================
module sema;

import ast_def;
import lexer;
import parser;
import util_pure;


// S2: 前置声明（互相递归调用）
ls_bit64 check_block:(Sema*)s,p:(Parser*)p,blk:(ls_bit64)blk,fn_ret_ts:(TypeStr*)fn_ret_ts;
ls_bit64 check_func_body:(Sema*)s,p:(Parser*)p,d:(ls_bit64)d;
ls_bit64 check_if_body:(Sema*)s,p:(Parser*)p,stmt:(ls_bit64)stmt,fn_ret_ts:(TypeStr*)fn_ret_ts;
ls_bit64 check_for_body:(Sema*)s,p:(Parser*)p,stmt:(ls_bit64)stmt,fn_ret_ts:(TypeStr*)fn_ret_ts;
ls_bit64 check_var_decl_local:(Sema*)s,p:(Parser*)p,stmt:(ls_bit64)stmt;
ls_bit64 check_return_contract_s:(Sema*)s,p:(Parser*)p,node:(ls_bit64)node,fn_ret_ts:(TypeStr*)fn_ret_ts;
ls_bit64 check_var_contract_s:(Sema*)s,p:(Parser*)p,node:(ls_bit64)node,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len;
ls_bit64 check_pred_form:(Parser*)p,s:(Sema*)s,cond:(ls_bit64)cond,what_ptr:(ls_bit64)what_ptr,what_len:(ls_bit64)what_len;
ls_bit64 pred_has_at:(Parser*)p,n:(ls_bit64)n;
ls_bit64 ast_refs_ident:(Parser*)p,n:(ls_bit64)n,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len;
ls_bit64 ast_has_ident_in:(Parser*)p,n:(ls_bit64)n,init:(ls_bit64)init;
open ls_bit64 check_module:(Sema*)s,p:(Parser*)p,ast_id:(ls_bit64)ast_id;
ls_bit64 check_expr_s31:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id;

ls_bit64 check_struct_decl:(Sema*)s,p:(Parser*)p,st:(SymTab*)st,d:(ls_bit64)d;
ls_bit64 sw_int_to_dec:(ls_bit64)buf,cap:(ls_bit64)cap,v:(ls_bit64)v;
ls_bit64 struct_msg_over64:(Sema*)s,p:(Parser*)p,d:(ls_bit64)d,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,n_fields:(ls_bit64)n_fields;
ls_bit64 check_enum_decl:(Sema*)s,p:(Parser*)p,st:(SymTab*)st,d:(ls_bit64)d;
ls_bit64 check_typedef_decl:(Parser*)p,st:(SymTab*)st,d:(ls_bit64)d;
ls_bit64 check_func_decl_s1:(Sema*)s,p:(Parser*)p,st:(SymTab*)st,d:(ls_bit64)d,is_main:(ls_bit64)is_main;
ls_bit64 check_var_decl_s1:(Parser*)p,st:(SymTab*)st,d:(ls_bit64)d;

// ===== SymTab 结构体（线性 SoA，无哈希）=====
// S0 只声明，S1 填逻辑
open bitGroup SymTab {
    // 作用域栈：每个 scope 是 [scope_start[i], scope_end[i]) 的 sym 区间
    ls_bit64 *scope_start;
    ls_bit64 *scope_end;
    ls_bit64 n_scopes;
    ls_bit64 cap_scopes;

    // 符号 SoA
    ls_bit64 *sym_kind;        // SymbolKind：SYM_NONE / SYM_VAR / ...
    ls_bit64 *sym_name_ptr;
    ls_bit64 *sym_name_len;
    ls_bit64 *sym_node;        // AST id
    ls_bit64 *sym_type_node;   // AST_TYPE id（0 = 无类型）
    ls_bit64 *sym_scope;       // 所属 scope
    ls_bit64 n_syms;
    ls_bit64 cap_syms;

    // const 值
    ls_bit64 *sym_const_val;
    ls_bit64 *sym_has_const;

    // FUNC 参数个数（注册时本地 Parser 算好，避免跨模块 AST id 空间错位）
    ls_bit64 *sym_param_count;

    // ★ 2026-12-13（修 BUG-1 私有可见性，方案C）：
    //   sym_module : 函数符号定义所在模块序号（两遍检查时按模块递增）
    //   sym_vis    : 1 = 对本模块外可见（open/extern 或主模块自有），0 = 仅本模块内可见
    //   调用解析时：vis==1 或 module==当前模块 才允许调用；否则报未定义。
    ls_bit64 *sym_module;
    ls_bit64 *sym_vis;
    // 当前正在检查的模块序号（由驱动按模块设置，配合 sym_module 判可见性）
    ls_bit64 cur_module;

    // S3: 类型字符串（S3.1 先声明，S3.2 才填）
    ls_bit64 *sym_type_str_ptr;   // 类型名 ptr（如 "ls_bit64"）
    ls_bit64 *sym_type_str_len;   // 类型名 len
    ls_bit64 *sym_type_depth;     // 指针层数
    ls_bit64 *sym_type_is_float;  // 是否浮点
    ls_bit64 *sym_type_is_struct; // 是否结构体
    ls_bit64 cur_depth;   // ← 新增：当前栈深

    // ★ 2026-12-09 跨模块结构体根治：结构体字段布局预计算（对齐 C 版 Symbol.field_*）。
    //   声明时用定义它的 Parser 算好，跨模块访问只读本表，不再碰 AST id。
    ls_bit64 *sym_n_fields;     // 该符号若是结构体：字段数（非结构体 = 0）
    ls_bit64 *sym_field_base;   // 该符号字段在扁平池 field_* 的起始下标
    ls_bit64 n_fields;          // 扁平字段池总数
    ls_bit64 cap_fields;        // 扁平字段池容量
    ls_bit64 *field_name_ptr;
    ls_bit64 *field_name_len;
    ls_bit64 *field_type_ptr;   // 归一化基础类型名 ptr
    ls_bit64 *field_type_len;
    ls_bit64 *field_type_depth;
    ls_bit64 *field_type_is_float;
    ls_bit64 *field_type_is_struct;   // 字段本身是结构体（嵌套）
    ls_bit64 *field_type_struct_sym;  // 字段若是结构体，指向 SymTab 里该结构体符号索引（0-1 = 无）
    ls_bit64 *field_offset;     // 字节偏移（预计算）
    ls_bit64 *sym_struct_size;  // 结构体总大小（字节，对齐 C 版 Symbol.struct_size）
}


// ===== S3: Sema 结构体（错误收集）=====
open bitGroup Sema {
    SymTab *st;

    // 错误数组
    ls_bit64 *err_line;
    ls_bit64 *err_col;
    ls_bit64 *err_msg_ptr;
    ls_bit64 *err_msg_len;
    ls_bit64 *err_hint_ptr;   /* v2.0：正确写法示例（0 = 无）*/
    ls_bit64 *err_hint_len;
    ls_bit64 n_errors;
    ls_bit64 cap_errors;
    ls_bit64 in_or_chain;   // S3.3: 当前是否在 or 链内（stop_or 检查）
    // v2.0 契约开关（2026-11-11）：与 C 侧 ls_sema_set_contract_flags 对齐
    //   check_contract : 1 = @yes（默认），0 = @no
    //   emit_contract  : 1 = @yes_bin（默认），0 = @no_bin
    ls_bit64 check_contract;
    ls_bit64 emit_contract;
    // v2.0（2026-11-11）：当前正在检查的函数节点 id（规则 18 用）
    //   与 C 侧 ls_sema_set_current_func / get_current_func 对齐
    //   0 = 不在函数体内
    ls_bit64 cur_func;
    // ★ 2026-12-02（对齐 C 侧 func.ensure_cond）：ENSURE:cond 返回契约条件 AST id
    //   顶层是函数时 = 该函数 ensure_cond；进函数体时 = check_func_body 处 save/restore
    ls_bit64 cur_ensure_cond;
    ls_bit64 saved_ensure;
    // ★ 2026-12-04（对齐 C 版语义）：当前函数体的符号起点（进入函数作用域那刻的 st.n_syms）
    //   命名唯一性检查只在此下标之后查，天然不串到上一个函数。-1 = 不在函数体内
    ls_bit64 cur_func_sym_start;
    // ★ 2026-12-13（修 BUG-1 私有可见性）：当前检查的模块是否为主模块（入口）。
    //   仅主模块的私有函数可注册；非主模块只注册 open / extern 函数（对齐 C 版方案B）。
    ls_bit64 cur_is_main;
    // ★ 2026-12-13（方案C）：当前正在检查的模块序号；配合 sym_module 做调用期可见性判定。
    ls_bit64 cur_module;
    // ★ 2026-12-16（对齐 C 版 FlexBind）：柔性数组绑定跟踪
    //   flex_meta 每项 16 字节：name_ptr(8) name_len(8)；flex_bound_flags 对应位=1 已绑定
    ls_bit64 flex_n;
    ls_bit64 *flex_name_ptr;
    ls_bit64 *flex_name_len;
    ls_bit64 *flex_is_bound;
}

open bitGroup ErrMsg {
    ls_bit64 ptr;
    ls_bit64 len;
};

TypeStr *make_type_str:(ls_bit64)ptr,len:(ls_bit64)len,depth:(ls_bit64)depth,is_float:(ls_bit64)is_float,is_struct:(ls_bit64)is_struct;
TypeStr *type_from_ast:(Parser*)p,st:(SymTab*)st,type_node:(ls_bit64)type_node;
ls_bit64 type_eq:(TypeStr*)a,b:(TypeStr*)b;
ls_bit64 type_compat:(TypeStr*)a,b:(TypeStr*)b;
ls_bit64 type_bits:(TypeStr*)t;
TypeStr * check_expr:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id;
ls_bit64 check_assign_s32:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id;
ls_bit64 eval_const_expr:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id,ctx:(EvalCtx*)ctx,out_val:(ls_bit64*)out_val;
ls_bit64 check_call_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id;
ls_bit64 mem_param_arg_check:(Sema*)s,p:(Parser*)p,param_ts:(TypeStr*)param_ts,arg_id:(ls_bit64)arg_id,arg_ts:(TypeStr*)arg_ts,idx:(ls_bit64)idx,fname_ptr:(ls_bit64)fname_ptr,fname_len:(ls_bit64)fname_len;
ls_bit64 ts_is_integer:(TypeStr*)t;
ls_bit64 ts_write_named:(TypeStr*)t,out:(ls_bit64)out,cap:(ls_bit64)cap;
ls_bit64 arg_kind_check:(Sema*)s,p:(Parser*)p,param_ts:(TypeStr*)param_ts,arg_id:(ls_bit64)arg_id,arg_ts:(TypeStr*)arg_ts,idx:(ls_bit64)idx,fname_ptr:(ls_bit64)fname_ptr,fname_len:(ls_bit64)fname_len,arg_is_array:(ls_bit64)arg_is_array;
TypeStr * check_call_contract_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id;

// 传参是否「有表达式」
//   IDENT / 字面量 / 下标 / 成员 / 解引用 / 强转 → 无表达式（0）
//   其余（二元、一元、调用、赋值…）→ 有表达式（1）


ls_bit64 contract_cmp_op:(ls_bit64)op;
ls_bit64 contract_pred_call:(Sema*)s,p:(Parser*)p,cond:(ls_bit64)cond,out_val:(ls_bit64*)out_val;

ls_bit64 check_return_s32:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id,fn_ret_ts:(TypeStr*)fn_ret_ts;
ls_bit64 expr_contains_name:(Parser*)p,node:(ls_bit64)node,nptr:(ls_bit64)nptr,nlen:(ls_bit64)nlen;
ls_bit64 contract_check_return_ident:(Sema*)s,p:(Parser*)p,ret_id:(ls_bit64)ret_id,ret_expr:(ls_bit64)ret_expr;
TypeStr * check_binary_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id;
TypeStr * check_unary_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id;

TypeStr * check_member_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id;
TypeStr * check_member_base_ts:(Sema*)s,p:(Parser*)p,base_id:(ls_bit64)base_id;
TypeStr * check_subscript_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id;
TypeStr * check_addr_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id;
TypeStr * check_deref_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id;
ls_bit64 check_addr_stars:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id,operand_id:(ls_bit64)operand_id;

// ★ 2026-12-11（对齐 C 版 sema 枚举规则，阶段2）：枚举类型辅助判定
//   sema_is_enum_type_name: name 是否是 bitSort 类型名
//   sema_enum_underlying_type: 取枚举底层整数类型名（显式 base_type 优先，否则按值宽推断）
//   sema_enum_type_of_const: 常量名若是枚举成员 → 返回所属 bitSort 名
//   sema_expr_enum_type: 表达式（IDENT）若是枚举 → 返回枚举类型名
ls_bit64 sema_is_enum_type_name:(Sema*)s,p:(Parser*)p,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len;
ls_bit64 sema_enum_underlying_type:(Sema*)s,p:(Parser*)p,enum_ptr:(ls_bit64)enum_ptr,enum_len:(ls_bit64)enum_len,out_ptr:(ls_bit64*)out_ptr,out_len:(ls_bit64*)out_len,out_w:(ls_bit64*)out_w;
ls_bit64 sema_enum_type_of_const:(Sema*)s,p:(Parser*)p,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,out_ptr:(ls_bit64*)out_ptr,out_len:(ls_bit64*)out_len;
ls_bit64 sema_expr_enum_type:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id,out_ptr:(ls_bit64*)out_ptr,out_len:(ls_bit64*)out_len;
// ★ 2026-12-11（阶段2）：调用传参的枚举专项检查。命中枚举返回 1（并已报错/放行），非枚举返回 0。
ls_bit64 enum_call_arg_check:(Sema*)s,p:(Parser*)p,param_ts:(TypeStr*)param_ts,arg_node:(ls_bit64)arg_node;

ls_bit64_symbol symtab_lookup:(SymTab*)st,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len;



// ===== S3.2: 类型表示 =====
open bitGroup TypeStr {
    ls_bit64 ptr;        // 类型名 ptr（如 "ls_bit64"）
    ls_bit64 len;        // 类型名 len
    ls_bit64 depth;      // 指针层数（S3.2 用 flags 近似）
    ls_bit64 is_float;
    ls_bit64 is_struct;
};

// ============================================================
// 类型名字符串常量（字面量直传 ls_bit64 形参被 C 版禁止 → 统一经命名函数取地址）
// ============================================================
ls_bit64 cs_ty_int_lit:(){
    return "ls_int_lit";
}

ls_bit64 cs_ty_ls_bool:(){
    return "ls_bool";
}

ls_bit64 cs_ty_ls_bit:(){
    return "ls_bit";
}

ls_bit64 cs_ty_ls_bit8:(){
    return "ls_bit8";
}

ls_bit64 cs_ty_ls_bit16:(){
    return "ls_bit16";
}

ls_bit64 cs_ty_ls_bit32:(){
    return "ls_bit32";
}

ls_bit64 cs_ty_ls_bit64:(){
    return "ls_bit64";
}

ls_bit64 cs_ty_ls_bit128:(){
    return "ls_bit128";
}

ls_bit64 cs_ty_ls_bit256:(){
    return "ls_bit256";
}

ls_bit64 cs_ty_ls_bit512:(){
    return "ls_bit512";
}

ls_bit64 cs_ty_ls_mem:(){
    return "ls_mem";
}

ls_bit64 cs_ty_f64:(){
    return "ls_bit1_bit11_bit52";
}

ls_bit64 cs_ty_f32:(){
    return "ls_bit1_bit8_bit23";
}

ls_bit64 cs_ty_u64:(){
    return "ls_bit64_bit64";
}





open bitGroup EvalCtx {
    ls_bit64 *param_names;
    ls_bit64 *param_name_lens;
    ls_bit64 *param_const_vals;
    ls_bit64 n_params;
};

// S0：空实现，S1 填
open SymTab * symtab_new:(){
    ls_mem *sm = ls_alloc:512;
    SymTab *st = sm;
    st.n_scopes = 0;
    st.cap_scopes = 0;
    st.cur_depth = 0;
    st.n_syms = 0;
    st.cap_syms = 0;
    st.scope_start = 0;
    st.scope_end = 0;
    st.sym_kind = 0;
    st.sym_name_ptr = 0;
    st.sym_name_len = 0;
    st.sym_node = 0;
    st.sym_type_node = 0;
    st.sym_scope = 0;
    st.sym_const_val = 0;
    st.sym_has_const = 0;
    st.sym_param_count = 0;
    st.sym_module = 0;
    st.sym_vis = 0;
    st.cur_module = 0;
    st.sym_type_str_ptr = 0;
    st.sym_type_str_len = 0;
    st.sym_type_depth = 0;
    st.sym_type_is_float = 0;
    st.sym_type_is_struct = 0;
    st.sym_n_fields = 0;
    st.sym_field_base = 0;
    st.n_fields = 0;
    st.cap_fields = 0;
    st.field_name_ptr = 0;
    st.field_name_len = 0;
    st.field_type_ptr = 0;
    st.field_type_len = 0;
    st.field_type_depth = 0;
    st.field_type_is_float = 0;
    st.field_type_is_struct = 0;
    st.field_type_struct_sym = 0;
    st.field_offset = 0;
    st.sym_struct_size = 0;
    return st;
}


// ============================================================
// S3.1: Sema 生命周期 + 错误收集
// ============================================================
open Sema * sema_new:(SymTab*)st{
    ls_mem *sm = ls_alloc:200;
    Sema *s = sm;
    s.st = st;
    s.err_line = 0;
    s.err_col = 0;
    s.err_msg_ptr = 0;
    s.err_msg_len = 0;
    s.err_hint_ptr = 0;
    s.err_hint_len = 0;
    s.n_errors = 0;
    s.cap_errors = 0;
    s.in_or_chain = 0;
    s.check_contract = g_contract_check;   // 默认 @yes（可被命令行提前改）
    s.emit_contract = 1;                   // 默认 @yes_bin
    s.cur_func_sym_start = 0 - 1;          // 不在函数体内
    s.cur_is_main = 0;                      // 默认非主模块（sema_run 逐模块设置）
    s.cur_module = 0;
    s.flex_n = 0;
    s.flex_name_ptr = ls_alloc:4096;
    s.flex_name_len = ls_alloc:4096;
    s.flex_is_bound = ls_alloc:4096;
    return s;
}

// 设置当前模块序号（避免调用方写 s.st.cur_module 这种嵌套成员访问）
open ls_bit64 sema_set_cur_module:(Sema*)s,m:(ls_bit64)m{
    SymTab *stt = s.st;
    stt.cur_module = m;
    return 0;
}


// ============================================================
// v2.0 契约开关（2026-11-11）
//   语义检查 @yes/@no + 是否编进二进制 @yes_bin/@no_bin
//   g_contract_emit 是模块级镜像，供 IR 阶段查询（那层拿不到 Sema）
// ============================================================
ls_bit64 g_contract_emit = 1;
// v2.0（2026-11-11）：模块级检查开关镜像，供 main() 在 sema_new 之前设置
//   （命令行 --no-contract 早于 Sema 创建，只能先落全局，再同步进 Sema）
ls_bit64 g_contract_check = 1;

open ls_bit64 sema_set_contract_flags:(Sema*)s,check:(ls_bit64)check,emit:(ls_bit64)emit{
    or (s == 0) { return 0; };
    s.check_contract = check;
    s.emit_contract = emit;
    g_contract_check = check;
    or (check != 0 && emit != 0) { g_contract_emit = 1; };
    or (check == 0 || emit == 0) { g_contract_emit = 0; };
    return 0;
}


ls_bit64 sema_check_contract:(Sema*)s{
    or (s == 0) { return 0; };
    return s.check_contract;
}


ls_bit64 sema_emit_contract:(Sema*)s{
    // @no 时忽略 @yes_bin
    or (s == 0) { return 0; };
    or (s.check_contract == 0) { return 0; };
    return s.emit_contract;
}


ls_bit64 contract_emit_enabled:(){
    return g_contract_emit;
}


// --protocol-print：协议打印开关（默认 0）
//   1 = 每个函数协议传参在运行期打一行 [proto] <名>#<序号> = <值> 到 stderr
ls_bit64 g_protocol_print = 0;

ls_bit64 protocol_print_enabled:(){
    return g_protocol_print;
}


open ls_bit64 ir_set_protocol_print:(ls_bit64)on{
    g_protocol_print = on;
    return 0;
}


// 严格契约模式（--strict-contract），默认 0
//   1 = 强制「必须写」类规则：
//       open + 有参数     → 必须有 @EnterMust
//       open + 非 ls_void → 必须有 @OutputEnsures
//   默认关的原因：存量 351 个 open 函数未补契约。
ls_bit64 g_contract_strict = 0;

open ls_bit64 sema_set_contract_strict:(Sema*)s,strict:(ls_bit64)strict{
    or (s == 0) { return 0; };
    or (strict != 0) { g_contract_strict = 1; };
    or (strict == 0) { g_contract_strict = 0; };
    return 0;
}


ls_bit64 contract_strict_enabled:(){
    return g_contract_strict;
}


// ============================================================
// S3.2: 类型构造 / 判断
// ============================================================
TypeStr *make_type_str:(ls_bit64)ptr,len:(ls_bit64)len,depth:(ls_bit64)depth,is_float:(ls_bit64)is_float,is_struct:(ls_bit64)is_struct{
    ls_mem *tm = ls_alloc:40;
    TypeStr *t = tm;
    t.ptr = ptr;
    t.len = len;
    t.depth = depth;
    t.is_float = is_float;
    t.is_struct = is_struct;
    return t;
}


TypeStr *type_from_ast:(Parser*)p,st:(SymTab*)st,type_node:(ls_bit64)type_node{
    or (type_node == 0) {
        ls_bit64 _hv349 = cs_ty_ls_bit64:;
        return make_type_str:_hv349,len:8,depth:0,is_float:0,is_struct:0;
    };
    or ((get_ast_kind:p,id:type_node) != AST_TYPE) {
        ls_bit64 _hv352 = cs_ty_ls_bit64:;
        return make_type_str:_hv352,len:8,depth:0,is_float:0,is_struct:0;
    };
    ls_bit64 name_ptr = get_ast_name_ptr:p,id:type_node;
    ls_bit64_size name_len = get_ast_name_len:p,id:type_node;

    /* ← 新增：归一化（保留类型 → 基础类型） */
    ls_bit64 _hv73 = as_lit:"ls_bit128";
    or ((str_eq:name_ptr,len:name_len,lit:_hv73,lit_len:9) == 1) {
        name_ptr = "ls_bit64"; name_len = 8;
    };
    ls_bit64 _hv74 = as_lit:"ls_bit128_symbol";
    or ((str_eq:name_ptr,len:name_len,lit:_hv74,lit_len:16) == 1) {
        name_ptr = "ls_bit64_symbol"; name_len = 15;
    };
    ls_bit64 _hv75 = as_lit:"ls_bit256";
    or ((str_eq:name_ptr,len:name_len,lit:_hv75,lit_len:9) == 1) {
        name_ptr = "ls_bit64"; name_len = 8;
    };
    ls_bit64 _hv76 = as_lit:"ls_bit256_symbol";
    or ((str_eq:name_ptr,len:name_len,lit:_hv76,lit_len:16) == 1) {
        name_ptr = "ls_bit64_symbol"; name_len = 15;
    };
    ls_bit64 _hv77 = as_lit:"ls_bit512";
    or ((str_eq:name_ptr,len:name_len,lit:_hv77,lit_len:9) == 1) {
        name_ptr = "ls_bit64"; name_len = 8;
    };
    ls_bit64 _hv78 = as_lit:"ls_bit512_symbol";
    or ((str_eq:name_ptr,len:name_len,lit:_hv78,lit_len:16) == 1) {
        name_ptr = "ls_bit64_symbol"; name_len = 15;
    };
    ls_bit64 _hv80 = as_lit:"ls_bit64_bit64";
    or ((str_eq:name_ptr,len:name_len,lit:_hv80,lit_len:14) == 1) {
        name_ptr = "ls_bit1_bit11_bit52"; name_len = 19;
    };
    
    ls_bit64 flags = get_ast_flags:p,id:type_node;
    ls_bit64 depth = flags & AST_FLAG_TYPE_PTR_DEPTH_MASK;    /* bit 0-3 = ptr_depth */

    
    // 如果 name 是 typedef，穿透到 base_type
    ls_bit64_symbol tsym0 = symtab_lookup_global:st,name_ptr:name_ptr,name_len:name_len;
    or (tsym0 < st.n_syms) {
        ls_bit64 tk0[] = st.sym_kind;
        or (tk0[tsym0] == SYM_TYPE) {
            ls_bit64 sn0[] = st.sym_node;
            ls_bit64 node0 = sn0[tsym0];
            or (node0 != 0 && (get_ast_kind:p,id:node0) == AST_TYPEDEF_DECL) {
                ls_bit64 base_type = get_ast_child1:p,id:node0;
                TypeStr *base_ts = type_from_ast:p,st:st,type_node:base_type;
                or (base_ts != 0) {
                    return make_type_str:(base_ts.ptr),len:(base_ts.len),depth:(base_ts.depth + depth),is_float:(base_ts.is_float),is_struct:(base_ts.is_struct);
                };
            };
        };
    };

    ls_bit64 is_float = 0;
    ls_bit64 _hv89 = as_lit:"ls_bit1_bit8_bit23";
    ls_bit64 _hv90 = as_lit:"ls_bit1_bit11_bit52";
    ls_bit64 _hv91 = as_lit:"ls_bit64_bit64";
    or ((str_eq:name_ptr,len:name_len,lit:_hv89,lit_len:18) == 1 ||
        (str_eq:name_ptr,len:name_len,lit:_hv90,lit_len:19) == 1 ||
        (str_eq:name_ptr,len:name_len,lit:_hv91,lit_len:14) == 1) {
        is_float = 1;
    };

    ls_bit64 is_struct = 0;
    ls_bit64_symbol tsym = symtab_lookup_global:st,name_ptr:name_ptr,name_len:name_len;
    or (tsym < st.n_syms) {
        ls_bit64 tk[] = st.sym_kind;
        or (tk[tsym] == SYM_TYPE) {
            // ★ 2026-12-09：is_struct 以「符号表里有预计算字段布局」为主判据（跨模块稳）
            ls_bit64 tnf[] = st.sym_n_fields;
            or (tnf[tsym] > 0) {
                is_struct = 1;
            } or (1) {
                ls_bit64 sn2[] = st.sym_node;
                ls_bit64 node2 = sn2[tsym];
                or (node2 != 0 && (get_ast_kind:p,id:node2) == AST_STRUCT_DECL) {
                    is_struct = 1;
                };
            };
        };
    };



    return make_type_str:name_ptr,len:name_len,depth:depth,is_float:is_float,is_struct:is_struct;
}


ls_bit64 type_eq:(TypeStr*)a,b:(TypeStr*)b{
    ls_bit64 av = a;
    ls_bit64 bv = b;
    or (av == 0 || bv == 0) { return 0; };
    or (a.depth != b.depth) { return 0; };
    or (a.len != b.len) { return 0; };
    or ((str_eq:(a.ptr),len:(a.len),lit:(b.ptr),lit_len:(b.len)) != 1) { return 0; };
    return 1;
}


ls_bit64 type_compat:(TypeStr*)a,b:(TypeStr*)b{
    ls_bit64 av = a;
    ls_bit64 bv = b;
    or (av == 0 || bv == 0) { return 1; };
    or ((type_eq:a,b:b) == 1) { return 1; };

    ls_bit64 _hv92 = as_lit:"ls_int_lit";
    ls_bit64 a_intlit = str_eq:(a.ptr),len:(a.len),lit:_hv92,lit_len:10;
    ls_bit64 _hv93 = as_lit:"ls_int_lit";
    ls_bit64 b_intlit = str_eq:(b.ptr),len:(b.len),lit:_hv93,lit_len:10;
    // ★ 2026-12-16（对齐 C 版 types_compatible_impl）：ls_int_lit 与任何类型兼容
    or (a_intlit == 1) { return 1; };
    or (b_intlit == 1) { return 1; };

    ls_bit64 _hv97 = as_lit:"ls_mem";
    ls_bit64 a_mem = (str_eq:(a.ptr),len:(a.len),lit:_hv97,lit_len:6) == 1;
    ls_bit64 _hv98 = as_lit:"ls_mem";
    ls_bit64 b_mem = (str_eq:(b.ptr),len:(b.len),lit:_hv98,lit_len:6) == 1;
    // ★ 2026-12-16（对齐 C 版指针解引用合法表）：ls_mem 是通用无类型指针，
    //   与任意类型（含 depth==0 的值）兼容 → `*m3 = a;` 合法
    or (a_mem == 1) { return 1; };
    or (b_mem == 1) { return 1; };

    // 指针 vs 非指针：非指针是 ls_bit* 兼容（C 版 types_compatible 同款）
    or (a.depth > 0 && b.depth == 0) {
        ls_bit64 _hv99 = as_lit:"ls_bit";
        or (b.len >= 6 && (str_eq:(b.ptr),len:6,lit:_hv99,lit_len:6) == 1) { return 1; };
    };


    or (a.depth > 0 && b.depth > 0) { return 1; };

    /* v2.0：连山铁律 —— ls_bit64 是 64 位通用槽。
     *   "ls_bit64 p = ls_alloc:n;" / "ls_bit64 c = some_bool;" 是全项目
     *   标准写法，所以只要有一侧是裸的 ls_bit64，就直接兼容。 */
                          ls_bit64 _hv101 = as_lit:"ls_bit64";
    ls_bit64 a_u64 = (a.depth == 0 && a.is_float == 0 && a.len == 8 &&
                      (str_eq:(a.ptr),len:8,lit:_hv101,lit_len:8) == 1);
                          ls_bit64 _hv103 = as_lit:"ls_bit64";
    ls_bit64 b_u64 = (b.depth == 0 && b.is_float == 0 && b.len == 8 &&
                      (str_eq:(b.ptr),len:8,lit:_hv103,lit_len:8) == 1);
    or (a_u64 == 1) { return 1; };
    or (b_u64 == 1) { return 1; };

    ls_bit64 _hv106 = as_lit:"ls_bit";
    ls_bit64 a_int = (a.len >= 6 && (str_eq:(a.ptr),len:6,lit:_hv106,lit_len:6) == 1 && a.depth == 0 && a.is_float == 0);
    ls_bit64 _hv107 = as_lit:"ls_bit";
    ls_bit64 b_int = (b.len >= 6 && (str_eq:(b.ptr),len:6,lit:_hv107,lit_len:6) == 1 && b.depth == 0 && b.is_float == 0);
    or (a_int == 1 && b_int == 1) { return 1; };

    or (a.is_float == 1 && b.is_float == 1) { return 1; };

    // 浮点和整数兼容（C 版 F2I 允许）
    ls_bit64 _hv108 = as_lit:"ls_bit";
    or (a.is_float == 1 && b.depth == 0 && b.len >= 6 && (str_eq:(b.ptr),len:6,lit:_hv108,lit_len:6) == 1) { return 1; };
    ls_bit64 _hv109 = as_lit:"ls_bit";
    or (b.is_float == 1 && a.depth == 0 && a.len >= 6 && (str_eq:(a.ptr),len:6,lit:_hv109,lit_len:6) == 1) { return 1; };

    return 0;
}



ls_bit64 type_bits:(TypeStr*)t{
    or (t == 0) { return 64; };
    ls_bit64 _hv110 = as_lit:"ls_int_lit";
    or ((str_eq:(t.ptr),len:(t.len),lit:_hv110,lit_len:10) == 1) { return 64; };
    ls_bit64 _hv111 = as_lit:"ls_bit8";
    or ((str_eq:(t.ptr),len:(t.len),lit:_hv111,lit_len:7) == 1) { return 8; };
    ls_bit64 _hv113 = as_lit:"ls_bit8_symbol";
    or ((str_eq:(t.ptr),len:(t.len),lit:_hv113,lit_len:14) == 1) { return 8; };
    ls_bit64 _hv116 = as_lit:"ls_bit16";
    or ((str_eq:(t.ptr),len:(t.len),lit:_hv116,lit_len:8) == 1) { return 16; };
    ls_bit64 _hv135 = as_lit:"ls_bit16_symbol";
    or ((str_eq:(t.ptr),len:(t.len),lit:_hv135,lit_len:15) == 1) { return 16; };
    ls_bit64 _hv136 = as_lit:"ls_bit32";
    or ((str_eq:(t.ptr),len:(t.len),lit:_hv136,lit_len:8) == 1) { return 32; };
    ls_bit64 _hv137 = as_lit:"ls_bit32_symbol";
    or ((str_eq:(t.ptr),len:(t.len),lit:_hv137,lit_len:15) == 1) { return 32; };
    ls_bit64 _hv138 = as_lit:"ls_bit64";
    or ((str_eq:(t.ptr),len:(t.len),lit:_hv138,lit_len:8) == 1) { return 64; };
    ls_bit64 _hv139 = as_lit:"ls_bit64_symbol";
    or ((str_eq:(t.ptr),len:(t.len),lit:_hv139,lit_len:15) == 1) { return 64; };
    ls_bit64 _hv140 = as_lit:"ls_bit1_bit8_bit23";
    or ((str_eq:(t.ptr),len:(t.len),lit:_hv140,lit_len:18) == 1) { return 32; };
    ls_bit64 _hv141 = as_lit:"ls_bit1_bit11_bit52";
    or ((str_eq:(t.ptr),len:(t.len),lit:_hv141,lit_len:19) == 1) { return 64; };
    ls_bit64 _hv142 = as_lit:"ls_bit64_bit64";
    or ((str_eq:(t.ptr),len:(t.len),lit:_hv142,lit_len:14) == 1) { return 64; };
    return 64;
}


ls_bit64 sema_ensure_err_cap:(Sema*)s{
    or (s.n_errors < s.cap_errors) { return 0; };
    ls_bit64 new_cap = s.cap_errors * 2;
    or (new_cap == 0) { new_cap = 8; };
    ls_bit64 old_bytes = s.cap_errors * 8;
    ls_bit64 new_bytes = new_cap * 8;
    s.err_line    = grow_arr:s.err_line,old_bytes:old_bytes,new_bytes:new_bytes;
    s.err_col     = grow_arr:s.err_col,old_bytes:old_bytes,new_bytes:new_bytes;
    s.err_msg_ptr = grow_arr:s.err_msg_ptr,old_bytes:old_bytes,new_bytes:new_bytes;
    s.err_msg_len = grow_arr:s.err_msg_len,old_bytes:old_bytes,new_bytes:new_bytes;
    s.err_hint_ptr = grow_arr:s.err_hint_ptr,old_bytes:old_bytes,new_bytes:new_bytes;
    s.err_hint_len = grow_arr:s.err_hint_len,old_bytes:old_bytes,new_bytes:new_bytes;
    s.cap_errors = new_cap;
    return 0;
}


ls_bit64 sema_add_error:(Sema*)s,line:(ls_bit64)line,col:(ls_bit64)col,msg_ptr:(ls_bit64)msg_ptr,msg_len:(ls_bit64)msg_len{
    return sema_add_error_ex:s,line:line,col:col,msg_ptr:msg_ptr,msg_len:msg_len,hint_ptr:0,hint_len:0;
}


/* v2.0：带「正确写法示例」的报错（hint_ptr == 0 表示无） */
ls_bit64 sema_add_error_ex:(Sema*)s,line:(ls_bit64)line,col:(ls_bit64)col,msg_ptr:(ls_bit64)msg_ptr,msg_len:(ls_bit64)msg_len,hint_ptr:(ls_bit64)hint_ptr,hint_len:(ls_bit64)hint_len{
    // ★ 2026-12-11（阶段2）：对齐 C 版 MAX_ERRORS=64，报满即停（超过不再收集）。
    or (s.n_errors >= 64) { return 0; };
    sema_ensure_err_cap:s;
    ls_bit64 idx = s.n_errors;
    ls_bit64 el[]  = s.err_line;
    ls_bit64 ec[]  = s.err_col;
    ls_bit64 emp[] = s.err_msg_ptr;
    ls_bit64 eml[] = s.err_msg_len;
    ls_bit64 ehp[] = s.err_hint_ptr;
    ls_bit64 ehl[] = s.err_hint_len;
    el[idx]  = line;
    ec[idx]  = col;
    emp[idx] = msg_ptr;
    eml[idx] = msg_len;
    ehp[idx] = hint_ptr;
    ehl[idx] = hint_len;
    s.n_errors = idx + 1;
    return 0;
}


// 拼错误消息：prefix + name + suffix，返回 msg_ptr，msg_len 通过参数返回
// S3.1 只用于 "check_ident 未定义 'x'"（前缀 + 名字 + 后缀）
ErrMsg *make_err_msg:(Parser *)p,prefix_ptr:(ls_bit64)prefix_ptr,prefix_len:(ls_bit64)prefix_len,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,suffix_ptr:(ls_bit64)suffix_ptr,suffix_len:(ls_bit64)suffix_len{
    ls_bit64 plen = ls_strlen:prefix_ptr;   // ← 不用 prefix_len，用 strlen
    ls_bit64 slen = ls_strlen:suffix_ptr;   // ← 不用 suffix_len
    ls_bit64 total = plen + name_len + slen;
    ls_mem *buf = ls_alloc:(total + 1);
    ls_bit64 bp = buf;
    ls_memcpy:bp,src:prefix_ptr,n:plen;
    ls_memcpy:(bp + plen),src:name_ptr,n:name_len;
    ls_memcpy:(bp + plen + name_len),src:suffix_ptr,n:slen;
    ls_mem *em = ls_alloc:16;
    ErrMsg *msg = em;
    msg.ptr = bp;
    msg.len = total;
    return msg;

}


// ============================================================
// S1: SymTab 操作
// KIND 编号用 enum SymbolKind（SYM_NONE / SYM_VAR / SYM_PARAM / SYM_FUNC / SYM_TYPE / SYM_CONST）
// ============================================================

ls_bit64 symtab_ensure_sym_cap:(SymTab*)st{
    or (st.n_syms < st.cap_syms) { return 0; };
    ls_bit64 new_cap = st.cap_syms * 2;
    or (new_cap == 0) { new_cap = 16; };
    ls_bit64 old_bytes = st.cap_syms * 8;
    ls_bit64 new_bytes = new_cap * 8;

    st.sym_kind       = grow_arr:st.sym_kind,old_bytes:old_bytes,new_bytes:new_bytes;
    st.sym_name_ptr   = grow_arr:st.sym_name_ptr,old_bytes:old_bytes,new_bytes:new_bytes;
    st.sym_name_len   = grow_arr:st.sym_name_len,old_bytes:old_bytes,new_bytes:new_bytes;
    st.sym_node       = grow_arr:st.sym_node,old_bytes:old_bytes,new_bytes:new_bytes;
    st.sym_type_node  = grow_arr:st.sym_type_node,old_bytes:old_bytes,new_bytes:new_bytes;
    st.sym_scope      = grow_arr:st.sym_scope,old_bytes:old_bytes,new_bytes:new_bytes;
    st.sym_const_val  = grow_arr:st.sym_const_val,old_bytes:old_bytes,new_bytes:new_bytes;
    st.sym_has_const  = grow_arr:st.sym_has_const,old_bytes:old_bytes,new_bytes:new_bytes;
    st.sym_param_count = grow_arr:st.sym_param_count,old_bytes:old_bytes,new_bytes:new_bytes;
    st.sym_module      = grow_arr:st.sym_module,old_bytes:old_bytes,new_bytes:new_bytes;
    st.sym_vis         = grow_arr:st.sym_vis,old_bytes:old_bytes,new_bytes:new_bytes;
    st.sym_n_fields     = grow_arr:st.sym_n_fields,old_bytes:old_bytes,new_bytes:new_bytes;
    st.sym_field_base   = grow_arr:st.sym_field_base,old_bytes:old_bytes,new_bytes:new_bytes;
    st.sym_struct_size  = grow_arr:st.sym_struct_size,old_bytes:old_bytes,new_bytes:new_bytes;
    st.cap_syms = new_cap;
    return 0;
}


ls_bit64 symtab_ensure_field_cap:(SymTab*)st,need:(ls_bit64)need{
    or (st.n_fields + need <= st.cap_fields) { return 0; };
    ls_bit64 new_cap = st.cap_fields;
    or (new_cap == 0) { new_cap = 64; };
    loop (; new_cap < st.n_fields + need ; ; ;) {
        new_cap = new_cap * 2;
    };
    ls_bit64 old_bytes = st.cap_fields * 8;
    ls_bit64 new_bytes = new_cap * 8;
    st.field_name_ptr       = grow_arr:st.field_name_ptr,old_bytes:old_bytes,new_bytes:new_bytes;
    st.field_name_len       = grow_arr:st.field_name_len,old_bytes:old_bytes,new_bytes:new_bytes;
    st.field_type_ptr       = grow_arr:st.field_type_ptr,old_bytes:old_bytes,new_bytes:new_bytes;
    st.field_type_len       = grow_arr:st.field_type_len,old_bytes:old_bytes,new_bytes:new_bytes;
    st.field_type_depth     = grow_arr:st.field_type_depth,old_bytes:old_bytes,new_bytes:new_bytes;
    st.field_type_is_float  = grow_arr:st.field_type_is_float,old_bytes:old_bytes,new_bytes:new_bytes;
    st.field_type_is_struct = grow_arr:st.field_type_is_struct,old_bytes:old_bytes,new_bytes:new_bytes;
    st.field_type_struct_sym= grow_arr:st.field_type_struct_sym,old_bytes:old_bytes,new_bytes:new_bytes;
    st.field_offset         = grow_arr:st.field_offset,old_bytes:old_bytes,new_bytes:new_bytes;
    st.cap_fields = new_cap;
    return 0;
}


ls_bit64 symtab_ensure_scope_cap:(SymTab*)st{
    or (st.n_scopes < st.cap_scopes) { return 0; };
    ls_bit64 new_cap = st.cap_scopes * 2;
    or (new_cap == 0) { new_cap = 8; };
    ls_bit64 old_bytes = st.cap_scopes * 8;
    ls_bit64 new_bytes = new_cap * 8;
    st.scope_start = grow_arr:st.scope_start,old_bytes:old_bytes,new_bytes:new_bytes;
    st.scope_end   = grow_arr:st.scope_end,old_bytes:old_bytes,new_bytes:new_bytes;
    st.cap_scopes = new_cap;
    return 0;
}


open ls_bit64 symtab_push_scope:(SymTab*)st{
    symtab_ensure_scope_cap:st;
    ls_bit64 idx = st.n_scopes;
    ls_bit64 ss[] = st.scope_start;
    ls_bit64 se[] = st.scope_end;
    ss[idx] = st.n_syms;
    se[idx] = st.n_syms;
    st.n_scopes = idx + 1;
    st.cur_depth = st.cur_depth + 1;
    return 0;
}


open ls_bit64 symtab_pop_scope:(SymTab*)st{
    or (st.n_scopes == 0) { return 0; };
    ls_bit64 idx = st.n_scopes - 1;
    ls_bit64 se[] = st.scope_end;
    se[idx] = st.n_syms;
    st.cur_depth = st.cur_depth - 1;
    return 0;
}


// 插入符号。返回插入的 sym 索引。
// kind 是 SymbolKind：SYM_VAR / SYM_PARAM / SYM_FUNC / SYM_TYPE / SYM_CONST
open ls_bit64 symtab_insert:(SymTab*)st,kind:(ls_bit64)kind,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,node:(ls_bit64)node,type_node:(ls_bit64)type_node,const_val:(ls_bit64)const_val,has_const:(ls_bit64)has_const{
    symtab_ensure_sym_cap:st;
    ls_bit64 kvk = kind;
    ls_bit64 idx = st.n_syms;
    ls_bit64 sk[]  = st.sym_kind;
    ls_bit64 snp[] = st.sym_name_ptr;
    ls_bit64 snl[] = st.sym_name_len;
    ls_bit64 sn[]  = st.sym_node;
    ls_bit64 stn[] = st.sym_type_node;
    ls_bit64 ss[]  = st.sym_scope;
    ls_bit64 scv[] = st.sym_const_val;
    ls_bit64 shc[] = st.sym_has_const;
    ls_bit64 spc[] = st.sym_param_count;

    sk[idx]  = kvk;
    snp[idx] = name_ptr;
    snl[idx] = name_len;
    sn[idx]  = node;
    stn[idx] = type_node;
    ss[idx]  = st.cur_depth - 1;
    scv[idx] = const_val;
    shc[idx] = has_const;
    spc[idx] = 0;
    ls_bit64 smd[] = st.sym_module;
    ls_bit64 svs[] = st.sym_vis;
    smd[idx] = 0;
    svs[idx] = 1;
    ls_bit64 snf[] = st.sym_n_fields;
    ls_bit64 sfb[] = st.sym_field_base;
    snf[idx] = 0;
    sfb[idx] = 0;
    st.n_syms = idx + 1;
    return idx;
}


// 查全局 scope（scope 0）。返回 sym 索引；未找到返回 st.n_syms。
open ls_bit64_symbol symtab_lookup_global:(SymTab*)st,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len{
    ls_bit64 j = 0;
    loop (; j < st.n_syms ; j = j + 1 ;0;) {
        ls_bit64 ss[] = st.sym_scope;
        or (ss[j] == 0) {
            ls_bit64 snl[] = st.sym_name_len;
            or (snl[j] == name_len) {
                ls_bit64 snp[] = st.sym_name_ptr;
                or ((str_eq:(snp[j]),len:name_len,lit:name_ptr,lit_len:name_len) == 1) {
                    return j;
                };
            };
        };
    };

    return st.n_syms;
}


// S3.1: 从内层到外层查符号。返回 sym 索引；未找到返回 st.n_syms。
ls_bit64_symbol symtab_lookup:(SymTab*)st,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len{
    ls_bit64 d = st.cur_depth;
    loop (; d > 0 ; ; ;) {
        d = d - 1;
        ls_bit64 j = st.n_syms;
        loop (; j > 0 ; ; ;) {
            j = j - 1;
            ls_bit64 ss[] = st.sym_scope;
            or (ss[j] == d) {
                ls_bit64 snl[] = st.sym_name_len;
                or (snl[j] == name_len) {
                    ls_bit64 snp[] = st.sym_name_ptr;
                    or ((str_eq:(snp[j]),len:name_len,lit:name_ptr,lit_len:name_len) == 1) {
                        return j;
                    };
                };
            };
        };

    };

    return st.n_syms;
}


// ★ 2026-12-04：函数体内命名唯一性 —— 在 [cur_func_sym_start, n_syms) 里按名字查。
//   只查函数体作用域范围，天然不串到上一个函数（cur_func_sym_start 由 check_func_body 记录）。
//   返回 sym 索引；未找到返回 st.n_syms。
//   ⚠️ 连山限制：or 块不能再套 or 块 → 全部摊平成单层 or + 状态变量。
ls_bit64_symbol symtab_lookup_in_func_body:(SymTab*)st,s:(Sema*)s,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,skip_node:(ls_bit64)skip_node{
    ls_bit64 start = s.cur_func_sym_start;
    or (start == 0 - 1) { return st.n_syms; };
    ls_bit64 j = st.n_syms;
    ls_bit64 hit1 = 0;
    ls_bit64 hit2 = 0;
    loop (; j > start ; ; ;) {
        j = j - 1;
        hit1 = 0;
        hit2 = 0;
        ls_bit64 sn[] = st.sym_node;
        or (sn[j] != skip_node) { hit1 = 1; };
        ls_bit64 snl[] = st.sym_name_len;
        or (snl[j] == name_len) { hit2 = 1; };
        or (hit1 == 1 && hit2 == 1) {
            ls_bit64 snp[] = st.sym_name_ptr;
            or ((str_eq:(snp[j]),len:name_len,lit:name_ptr,lit_len:name_len) == 1) {
                return j;
            };
        };
    };
    return st.n_syms;
}


// KIND 名（对齐 C 版 ls_symbol_kind_name）
ls_bit64 kind_name:(ls_bit64)kind{
    or (kind == SYM_NONE)  { return "NONE"; }
    or (kind == SYM_VAR)   { return "VAR"; }
    or (kind == SYM_PARAM) { return "PARAM"; }
    or (kind == SYM_FUNC)  { return "FUNC"; }
    or (kind == SYM_TYPE)  { return "TYPE"; }
    or (kind == SYM_CONST) { return "CONST"; }
    or (1) { return "UNKNOWN"; };
}


ls_bit64_size kind_name_len:(ls_bit64)kind{
    or (kind == SYM_NONE)  { return 4; }   // NONE
    or (kind == SYM_VAR)   { return 3; }   // VAR
    or (kind == SYM_PARAM) { return 5; }   // PARAM
    or (kind == SYM_FUNC)  { return 4; }   // FUNC
    or (kind == SYM_TYPE)  { return 4; }   // TYPE
    or (kind == SYM_CONST) { return 5; }   // CONST
    or (1) { return 7; };
}


// ============================================================
// S1: check_module —— 遍历顶层 decl，插符号
// ============================================================

open ls_bit64 check_struct_decl:(Sema*)s,p:(Parser*)p,st:(SymTab*)st,d:(ls_bit64)d{
    ls_bit64 name_ptr = get_ast_name_ptr:p,id:d;
    ls_bit64_size name_len = get_ast_name_len:p,id:d;

    // ★ 2026-12-16（dup 检查 #1/7）：结构体/bitSort 同名重复定义。
    //   前向声明只注册类型名，不参与重复判定（C 版 check_struct_decl 同口径）。
    ls_bit64 sflags0 = get_ast_flags:p,id:d;
    ls_bit64 s_is_fwd = sflags0 & AST_FLAG_STRUCT_IS_FORWARD;
    ls_bit64_symbol sy_prev = symtab_lookup_global:st,name_ptr:name_ptr,name_len:name_len;
    or (s_is_fwd == 0 && sy_prev < st.n_syms) {
        ls_bit64 sk_prev[] = st.sym_kind;
        or (sk_prev[sy_prev] == SYM_TYPE) {
            ls_bit64 sn_prev[] = st.sym_node;
            ls_bit64 pnode = sn_prev[sy_prev];
            or (pnode != 0 && pnode != d) {
                ls_bit64 pk_prev = get_ast_kind:p,id:pnode;
                ls_bit64 tag_ptr = "结构体";
                ls_bit64 tag_len = 9;
                or (pk_prev == AST_ENUM_DECL) { tag_ptr = " bitSort "; tag_len = 9; };
                ls_bit64 dp_pre = "重复定义 '";
                ls_bit64 dp_suf = "'";
                ErrMsg *dupmsg = make_err_msg:p,prefix_ptr:dp_pre,prefix_len:14,name_ptr:name_ptr,name_len:name_len,suffix_ptr:dp_suf,suffix_len:1;
                // 拼成 重复定义 'X'（此前已作为XX声明）
                ls_bit64 dup_tail = "（此前已作为";
                ls_bit64 tail_len = ls_strlen:dup_tail;
                ls_bit64 end_ptr = "声明）";
                ls_bit64 end_len = 9;
                ls_bit64 total_len = dupmsg.len + tail_len + tag_len + end_len;
                ls_bit64 full_ptr = ls_alloc:(total_len + 1);
                ls_memcpy:full_ptr,src:dupmsg.ptr,n:dupmsg.len;
                ls_memcpy:(full_ptr + dupmsg.len),src:dup_tail,n:tail_len;
                ls_memcpy:(full_ptr + dupmsg.len + tail_len),src:tag_ptr,n:tag_len;
                ls_memcpy:(full_ptr + dupmsg.len + tail_len + tag_len),src:end_ptr,n:end_len;
                ls_bit64 _dl = get_ast_line:p,id:d;
                ls_bit64 _dc = get_ast_col:p,id:d;
                sema_add_error:s,line:_dl,col:_dc,msg_ptr:full_ptr,msg_len:total_len;
            };
        };
    };

    // ★ 2026-12-16（dup 检查 #2/7）：同一 bitGroup 内字段重名 → 报错
    ls_bit64 nf_dup = ast_child_count:p,id:d;
    ls_bit64 di_dup = 0;
    loop (; di_dup < nf_dup ; di_dup = di_dup + 1 ;0;) {
        ls_bit64 fi_dup = ast_child:p,id:d,i:di_dup;
        or ((get_ast_kind:p,id:fi_dup) == AST_VAR_DECL) {
            ls_bit64 fnp = get_ast_name_ptr:p,id:fi_dup;
            ls_bit64 fnl = get_ast_name_len:p,id:fi_dup;
            ls_bit64 dj_dup = 0;
            loop (; dj_dup < di_dup ; dj_dup = dj_dup + 1 ;0;) {
                ls_bit64 fj_dup = ast_child:p,id:d,i:dj_dup;
                or ((get_ast_kind:p,id:fj_dup) == AST_VAR_DECL) {
                    ls_bit64 jnp = get_ast_name_ptr:p,id:fj_dup;
                    ls_bit64 jnl = get_ast_name_len:p,id:fj_dup;
                    or (fnl == jnl && (str_eq:fnp,len:fnl,lit:jnp,lit_len:jnl) == 1) {
                        ls_bit64 fp_pre = "结构体 '";
                        ls_bit64 fp_suf = "' 字段重复定义 '";
                        ErrMsg *fdup = make_err_msg:p,prefix_ptr:fp_pre,prefix_len:10,name_ptr:name_ptr,name_len:name_len,suffix_ptr:fp_suf,suffix_len:22;
                        ls_bit64 fpre_tail = "'";
                        ls_bit64 ftotal = fdup.len + fnl + 1;
                        ls_bit64 ffull = ls_alloc:(ftotal + 1);
                        ls_memcpy:ffull,src:fdup.ptr,n:fdup.len;
                        ls_memcpy:(ffull + fdup.len),src:fnp,n:fnl;
                        ls_memcpy:(ffull + fdup.len + fnl),src:fpre_tail,n:1;
                        ls_bit64 fq[] = ffull;
                        fq[ftotal] = 0;
                        ls_bit64 _fl = get_ast_line:p,id:fi_dup;
                        ls_bit64 _fc = get_ast_col:p,id:fi_dup;
                        sema_add_error:s,line:_fl,col:_fc,msg_ptr:ffull,msg_len:ftotal;
                        dj_dup = di_dup;
                    };
                };
            };
        };
    };

    // ★ 2026-12-01：bitGroup 单层字段数上限 64 —— 超过直接报错。
    //   原因：C 侧 Symbol 的 field_* 表是定长数组 [64]，超出会静默截断，
    //   导致「字段明明声明了却报 bitGroup 中无 X 字段」，极难定位。
    //   宁可在声明处明确报错，让人优化结构体（嵌套或拆分）。
    ls_bit64 n_decl_fields = ast_child_count:p,id:d;
    or (n_decl_fields >= 64) {
        struct_msg_over64:s,p:p,d:d,name_ptr:name_ptr,name_len:name_len,n_fields:n_decl_fields;
    };
    ls_bit64 sidx = symtab_insert:st,kind:SYM_TYPE,name_ptr:name_ptr,name_len:name_len,node:d,type_node:0,const_val:0,has_const:0;
    // ★ 2026-12-09：声明时用定义它的 Parser 预计算字段布局（跨模块根治）
    struct_compute_layout:st,p:p,d:d,sidx:sidx;
    return 0;
}


// ★ 2026-12-09 跨模块结构体根治：把结构体字段布局预计算进 SymTab 扁平池。
//   此时 p 是「定义该结构体的 Parser」，AST id 正确，之后访问只读本表。
// ★ 2026-12-16（对齐 C 版 sema.c:4978 align_up + sema_elem_align）：
//   结构体字段偏移 / 总大小按 C ABI 对齐（默认对齐=字段元素宽度，最大 8）
ls_bit64 align_up:(ls_bit64)v,(ls_bit64)a{
    or (a <= 1) { return v; };
    ls_bit64 r = v % a;
    or (r == 0) { return v; };
    return v + (a - r);
}

open ls_bit64 struct_compute_layout:(SymTab*)st,p:(Parser*)p,d:(ls_bit64)d,sidx:(ls_bit64)sidx{
    ls_bit64 nf = ast_child_count:p,id:d;
    ls_bit64 dnp = get_ast_name_ptr:p,id:d;
    ls_bit64 dnl = get_ast_name_len:p,id:d;
    symtab_ensure_field_cap:st,need:(nf + 1);
    ls_bit64 base = st.n_fields;
    ls_bit64 offset = 0;
    ls_bit64 max_align = 1;
    ls_bit64 fi = 0;
    loop (; fi < nf ; fi = fi + 1 ;0;) {
        ls_bit64 f = ast_child:p,id:d,i:fi;
        or ((get_ast_kind:p,id:f) == AST_VAR_DECL) {
            ls_bit64 fp = get_ast_name_ptr:p,id:f;
            ls_bit64 fl = get_ast_name_len:p,id:f;
            ls_bit64 ftype = get_ast_child1:p,id:f;
            ls_bit64 fflags = get_ast_flags:p,id:f;

            // 字段类型名（归一化 ls_bit* 变体）——用临时 Parser 解释？不，仍用定义 Parser
            ls_bit64 tptr = 0;
            ls_bit64 tlen = 8;
            ls_bit64 tdepth = 0;
            ls_bit64 tifloat = 0;
            ls_bit64 tistruct = 0;
            ls_bit64 tstructsym = 0 - 1;
            ls_bit64 elem = 8;
            or (ftype != 0 && (get_ast_kind:p,id:ftype) == AST_TYPE) {
                tptr = get_ast_name_ptr:p,id:ftype;
                tlen = get_ast_name_len:p,id:ftype;
                tptr = struct_norm_type_ptr:tptr,len:tlen;
                tlen = struct_norm_type_len:tptr,len:tlen;
                ls_bit64 tfl = get_ast_flags:p,id:ftype;
                tdepth = tfl & AST_FLAG_TYPE_PTR_DEPTH_MASK;
                tifloat = struct_type_is_float:tptr,len:tlen;
                // 是结构体？（在 SymTab 里查 SYM_TYPE 且已算字段布局）
                ls_bit64_symbol tj = symtab_lookup_global:st,name_ptr:tptr,name_len:tlen;
                or (tj < st.n_syms) {
                    ls_bit64 tk[] = st.sym_kind;
                    or (tk[tj] == SYM_TYPE) {
                        ls_bit64 tnf[] = st.sym_n_fields;
                        ls_bit64 tn[] = st.sym_node;
                        or (tn[tj] != 0 && (get_ast_kind:p,id:tn[tj]) == AST_STRUCT_DECL) {
                            tistruct = 1;
                            tstructsym = tj;
                        };
                    };
                };
                // 数组：（flags 维度位；或先按 8 字节宽）简化：有维度位则元素宽按基础类型
                or (tifloat == 1) { elem = 8; };
            };
            // ★ 字段元素宽：整数窄类型按实际字节（ls_bit8=1 / bit16=2 / bit32=4），
            //   浮点/指针/结构体/未知名一律 8；未知名回退 8（与 ir.ls type_name_width 口径一致）
            or (tdepth > 0 || tistruct == 1) { elem = 8; };
            or (tdepth == 0 && tistruct == 0) {
                ls_bit64 w = sema_type_width:tptr,tl:tlen;
                or (w == 0) {
                    // ★ 2026-12-16：枚举字段 —— 按 bitSort 的底层类型/成员值定宽
                    ls_bit64_symbol ej = symtab_lookup_global:st,name_ptr:tptr,name_len:tlen;
                    or (ej < st.n_syms) {
                        ls_bit64 ek[] = st.sym_kind;
                        ls_bit64 en[] = st.sym_node;
                        or (ek[ej] == SYM_TYPE && en[ej] != 0 && (get_ast_kind:p,id:en[ej]) == AST_ENUM_DECL) {
                            ls_bit64 enode = en[ej];
                            ls_bit64 ebt = get_ast_child1:p,id:enode;
                            or (ebt != 0 && (get_ast_kind:p,id:ebt) == AST_TYPE) {
                                ls_bit64 ebp = get_ast_name_ptr:p,id:ebt;
                                ls_bit64 ebl = get_ast_name_len:p,id:ebt;
                                ls_bit64 ebw = sema_type_width:ebp,tl:ebl;
                                or (ebw > 0) { w = ebw; };
                            };
                            or (w == 0) {
                                ls_bit64 env = ast_child_count:p,id:enode;
                                ls_bit64 emax = 0;
                                ls_bit64 ei = 0;
                                loop (; ei < env ; ei = ei + 1 ;0;) {
                                    ls_bit64 em = ast_child:p,id:enode,i:ei;
                                    ls_bit64 emv = get_ast_int:p,id:em;
                                    or (emv > emax) { emax = emv; };
                                };
                                or (emax <= 255) { w = 1; } or (emax <= 65535) { w = 2; } or (emax <= 4294967295) { w = 4; } or (1) { w = 8; };
                            };
                        };
                    };
                };
                or (w > 0) { elem = w; };
            };

            // ★ 2026-12-16：字段偏移先向上取整到自身 align（C ABI 布局）
            ls_bit64 falign = elem;
            or (falign <= 0) { falign = 8; };
            or (falign > 8) { falign = 8; };
            or (falign > max_align) { max_align = falign; };
            offset = align_up:offset,a:falign;

            ls_bit64 fidx = st.n_fields;
            ls_bit64 nfp[] = st.field_name_ptr;   nfp[fidx] = fp;
            ls_bit64 nfl[] = st.field_name_len;   nfl[fidx] = fl;
            ls_bit64 ftp[] = st.field_type_ptr;   ftp[fidx] = tptr;
            ls_bit64 ftl[] = st.field_type_len;   ftl[fidx] = tlen;
            ls_bit64 fdp[] = st.field_type_depth; fdp[fidx] = tdepth;
            ls_bit64 fif[] = st.field_type_is_float;  fif[fidx] = tifloat;
            ls_bit64 fis[] = st.field_type_is_struct; fis[fidx] = tistruct;
            ls_bit64 fss[] = st.field_type_struct_sym; fss[fidx] = tstructsym;
            ls_bit64 fof[] = st.field_offset;     fof[fidx] = offset;
            st.n_fields = fidx + 1;

            // 偏移推进：数组字段 = 维度乘积 × 元素宽；标量 = 元素宽（窄整数按实际字节）
            ls_bit64 step = elem;
            or (ftype != 0 && (get_ast_kind:p,id:ftype) == AST_TYPE) {
                ls_bit64 fnd = ast_get_n_dims:p,id:ftype;
                or (fnd > 0) {
                    ls_bit64_size fsz = ast_get_array_size:p,id:ftype;
                    // ★ 2026-12-16：柔性数组（array_size == -1 哨兵）不占 struct 大小
                    or (fsz == 0 - 1) { step = 0; };
                    or (fsz > 0) { step = elem * fsz; };
                };
            };
            offset = offset + step;
        };
    };
    ls_bit64 snf[] = st.sym_n_fields;
    ls_bit64 sfb[] = st.sym_field_base;
    snf[sidx] = st.n_fields - base;
    sfb[sidx] = base;
    // ★ 2026-12-16：总大小向上补齐到 max_align（C ABI）
    or (max_align > 1) { offset = align_up:offset,a:max_align; };
    // 结构体总大小（对齐 C 版 Symbol.struct_size；0 字段前向声明记 0）
    ls_bit64 sss[] = st.sym_struct_size;
    sss[sidx] = offset;
    return 0;
}


// 类型名归一化（ls_bit128/256/512 → ls_bit64 等），返回新 ptr / len
ls_bit64 struct_norm_type_ptr:(ls_bit64)ptr,len:(ls_bit64)len{
    ls_bit64 _hv128 = as_lit:"ls_bit128";
    or ((str_eq:ptr,len:len,lit:_hv128,lit_len:9) == 1) { return "ls_bit64"; };
    ls_bit64 _hv256 = as_lit:"ls_bit256";
    or ((str_eq:ptr,len:len,lit:_hv256,lit_len:9) == 1) { return "ls_bit64"; };
    ls_bit64 _hv512 = as_lit:"ls_bit512";
    or ((str_eq:ptr,len:len,lit:_hv512,lit_len:9) == 1) { return "ls_bit64"; };
    ls_bit64 _hv128s = as_lit:"ls_bit128_symbol";
    or ((str_eq:ptr,len:len,lit:_hv128s,lit_len:16) == 1) { return "ls_bit64_symbol"; };
    ls_bit64 _hv256s = as_lit:"ls_bit256_symbol";
    or ((str_eq:ptr,len:len,lit:_hv256s,lit_len:16) == 1) { return "ls_bit64_symbol"; };
    ls_bit64 _hv512s = as_lit:"ls_bit512_symbol";
    or ((str_eq:ptr,len:len,lit:_hv512s,lit_len:16) == 1) { return "ls_bit64_symbol"; };
    return ptr;
}
ls_bit64 struct_norm_type_len:(ls_bit64)ptr,len:(ls_bit64)len{
    ls_bit64 _hv128 = as_lit:"ls_bit128";
    or ((str_eq:ptr,len:len,lit:_hv128,lit_len:9) == 1) { return 8; };
    ls_bit64 _hv256 = as_lit:"ls_bit256";
    or ((str_eq:ptr,len:len,lit:_hv256,lit_len:9) == 1) { return 8; };
    ls_bit64 _hv512 = as_lit:"ls_bit512";
    or ((str_eq:ptr,len:len,lit:_hv512,lit_len:9) == 1) { return 8; };
    ls_bit64 _hv128s = as_lit:"ls_bit128_symbol";
    or ((str_eq:ptr,len:len,lit:_hv128s,lit_len:16) == 1) { return 15; };
    ls_bit64 _hv256s = as_lit:"ls_bit256_symbol";
    or ((str_eq:ptr,len:len,lit:_hv256s,lit_len:16) == 1) { return 15; };
    ls_bit64 _hv512s = as_lit:"ls_bit512_symbol";
    or ((str_eq:ptr,len:len,lit:_hv512s,lit_len:16) == 1) { return 15; };
    return len;
}
// 类型名 → 位宽（字节）：1/2/4/8。非整数类型返回 0。
// ★ 与 ir.ls 的 type_name_width 口径一致（sema 不 import ir，故本地留一份）
ls_bit64 sema_type_width:(ls_bit64)tp,tl:(ls_bit64)tl{
    or (tl <= 0) { return 0; };
    ls_bit64 _lt = as_lit:"ls_bit8";
    or ((str_eq:tp,len:tl,lit:_lt,lit_len:7) == 1)         { return 1; };
    ls_bit64 _lt2 = as_lit:"ls_bit8_symbol";
    or ((str_eq:tp,len:tl,lit:_lt2,lit_len:14) == 1) { return 1; };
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

ls_bit64 struct_type_is_float:(ls_bit64)ptr,len:(ls_bit64)len{
    ls_bit64 _hv89 = as_lit:"ls_bit1_bit8_bit23";
    ls_bit64 _hv90 = as_lit:"ls_bit1_bit11_bit52";
    ls_bit64 _hv91 = as_lit:"ls_bit64_bit64";
    or ((str_eq:ptr,len:len,lit:_hv89,lit_len:18) == 1 ||
        (str_eq:ptr,len:len,lit:_hv90,lit_len:19) == 1 ||
        (str_eq:ptr,len:len,lit:_hv91,lit_len:14) == 1) {
        return 1;
    };
    return 0;
}


// bitGroup 字段数超 64 的报错消息拼装（名字 + 中文前缀 + 字段数 + 中文后缀）
ls_bit64 struct_msg_over64:(Sema*)s,p:(Parser*)p,d:(ls_bit64)d,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,n_fields:(ls_bit64)n_fields{
    ls_bit64 tag[] = " 结构体中单层变量已经超过64最大值，请优化你的结构体（当前 ";
    ls_bit64 tail[] = " 个）";
    ls_bit64 numbuf[] = ls_alloc:32;
    ls_bit64 nlen = sw_int_to_dec:numbuf,cap:32,v:n_fields;
    ls_bit64_size tag_len = ls_strlen:tag;
    ls_bit64_size tail_len = ls_strlen:tail;
    ls_bit64 buflen = name_len + tag_len + nlen + tail_len;
    ls_bit64 buf[] = ls_alloc:(buflen + 1);
    ls_memcpy:buf,src:name_ptr,n:name_len;
    ls_memcpy:(buf + name_len),src:tag,n:tag_len;
    ls_memcpy:(buf + name_len + tag_len),src:numbuf,n:nlen;
    ls_memcpy:(buf + name_len + tag_len + nlen),src:tail,n:tail_len;
    ls_bit64 _hv1 = get_ast_line:p,id:d;
    ls_bit64 _hv2 = get_ast_col:p,id:d;
    sema_add_error:s,line:_hv1,col:_hv2,msg_ptr:buf,msg_len:buflen;
    return 0;
}


// 十进制整数 → 缓冲区（返回长度）。sema 侧拼错误消息里的数字用。
ls_bit64 sw_int_to_dec:(ls_bit64)buf,cap:(ls_bit64)cap,v:(ls_bit64)v{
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


open ls_bit64 check_enum_decl:(Sema*)s,p:(Parser*)p,st:(SymTab*)st,d:(ls_bit64)d{
    ls_bit64 name_ptr = get_ast_name_ptr:p,id:d;
    ls_bit64_size name_len = get_ast_name_len:p,id:d;

    // ★ 2026-12-16（dup 检查 #3/7）：bitSort 类型名重复（此前已作为 结构体/bitSort 声明）
    ls_bit64_symbol ey_prev = symtab_lookup_global:st,name_ptr:name_ptr,name_len:name_len;
    or (ey_prev < st.n_syms) {
        ls_bit64 ek_prev[] = st.sym_kind;
        or (ek_prev[ey_prev] == SYM_TYPE) {
            ls_bit64 en_prev[] = st.sym_node;
            ls_bit64 enode = en_prev[ey_prev];
            or (enode != 0 && enode != d) {
                ls_bit64 epk = get_ast_kind:p,id:enode;
                ls_bit64 etag_ptr = " bitSort ";
                ls_bit64 etag_len = 9;
                or (epk == AST_STRUCT_DECL) { etag_ptr = "结构体"; etag_len = 9; };
                ls_bit64 ep_pre = "重复定义 '";
                ls_bit64 ep_suf = "'";
                ErrMsg *emsg = make_err_msg:p,prefix_ptr:ep_pre,prefix_len:14,name_ptr:name_ptr,name_len:name_len,suffix_ptr:ep_suf,suffix_len:1;
                ls_bit64 etail = "（此前已作为";
                ls_bit64 etl = ls_strlen:etail;
                ls_bit64 eend = "声明）";
                ls_bit64 eel = 9;
                ls_bit64 etot = emsg.len + etl + etag_len + eel;
                ls_bit64 efull = ls_alloc:(etot + 1);
                ls_memcpy:efull,src:emsg.ptr,n:emsg.len;
                ls_memcpy:(efull + emsg.len),src:etail,n:etl;
                ls_memcpy:(efull + emsg.len + etl),src:etag_ptr,n:etag_len;
                ls_memcpy:(efull + emsg.len + etl + etag_len),src:eend,n:eel;
                ls_bit64 _el = get_ast_line:p,id:d;
                ls_bit64 _ec = get_ast_col:p,id:d;
                sema_add_error:s,line:_el,col:_ec,msg_ptr:efull,msg_len:etot;
            };
        };
    };

    symtab_insert:st,kind:SYM_TYPE,name_ptr:name_ptr,name_len:name_len,node:d,type_node:0,const_val:0,has_const:0;

    ls_bit64 n = ast_child_count:p,id:d;
    ls_bit64 i = 0;
    loop (; i < n ; i = i + 1 ;0;) {
        ls_bit64 v = ast_child:p,id:d,i:i;
        ls_bit64 vname_ptr = get_ast_name_ptr:p,id:v;
        ls_bit64_size vname_len = get_ast_name_len:p,id:v;
        ls_bit64 vval = get_ast_int:p,id:v;

        // ★ 2026-12-16（dup 检查 #4/7）：同 enum 内成员重名
        ls_bit64 dup_in = 0;
        ls_bit64 k = 0;
        loop (; k < i ; k = k + 1 ;0;) {
            ls_bit64 pv = ast_child:p,id:d,i:k;
            ls_bit64 pvp = get_ast_name_ptr:p,id:pv;
            ls_bit64 pvl = get_ast_name_len:p,id:pv;
            or (pvl == vname_len && (str_eq:vname_ptr,len:vname_len,lit:pvp,lit_len:pvl) == 1) { dup_in = 1; };
        };
        or (dup_in == 1) {
            // bitSort 'S' 成员重复定义 'A'
            ls_bit64 ip_pre = "bitSort '";
            ls_bit64 ip_suf = "' 成员重复定义 '";
            ErrMsg *im = make_err_msg:p,prefix_ptr:ip_pre,prefix_len:9,name_ptr:name_ptr,name_len:name_len,suffix_ptr:ip_suf,suffix_len:22;
            ls_bit64 mtail = "'";
            ls_bit64 mtot = im.len + vname_len + 1;
            ls_bit64 mfull = ls_alloc:(mtot + 1);
            ls_memcpy:mfull,src:im.ptr,n:im.len;
            ls_memcpy:(mfull + im.len),src:vname_ptr,n:vname_len;
            ls_memcpy:(mfull + im.len + vname_len),src:mtail,n:1;
            ls_bit64 mq[] = mfull;
            mq[mtot] = 0;
            ls_bit64 _ml = get_ast_line:p,id:d;
            ls_bit64 _mc = get_ast_col:p,id:d;
            sema_add_error:s,line:_ml,col:_mc,msg_ptr:mfull,msg_len:mtot;
        } or (1) {
            // ★ 2026-12-16（dup 检查 #5/7）：与已有的其他声明撞名（其他 bitSort 的成员 / 变量 / 函数 / 结构体名）
            ls_bit64_symbol cy_prev = symtab_lookup_global:st,name_ptr:vname_ptr,name_len:vname_len;
            ls_bit64 cy_conflict = 0;
            ls_bit64 cy_owner_ptr = "其他声明";
            ls_bit64 cy_owner_len = 12;
            or (cy_prev < st.n_syms) {
                ls_bit64 ck[] = st.sym_kind;
                ls_bit64 cn[] = st.sym_node;
                ls_bit64 cnode = cn[cy_prev];
                or (cnode != d) {
                    cy_conflict = 1;
                    or (cnode != 0 && (get_ast_kind:p,id:cnode) == AST_ENUM_DECL) { cy_owner_ptr = "其他 bitSort 的成员"; cy_owner_len = 24; };
                    or (cnode != 0 && (get_ast_kind:p,id:cnode) == AST_STRUCT_DECL) { cy_owner_ptr = "结构体名"; cy_owner_len = 12; };
                    or (ck[cy_prev] == SYM_FUNC) { cy_owner_ptr = "函数"; cy_owner_len = 6; };
                    or (ck[cy_prev] == SYM_VAR) { cy_owner_ptr = "变量"; cy_owner_len = 6; };
                    or (ck[cy_prev] == SYM_CONST && cnode == 0) { cy_owner_ptr = "const 或枚举成员"; cy_owner_len = 21; };
                };
            };
            or (cy_conflict == 1) {
                // bitSort 成员重复定义 '<v>'（已被<owner>占用）
                ls_bit64 cp_pre = "bitSort 成员重复定义 '";
                ls_bit64 cp_suf = "'";
                ErrMsg *cm = make_err_msg:p,prefix_ptr:cp_pre,prefix_len:28,name_ptr:vname_ptr,name_len:vname_len,suffix_ptr:cp_suf,suffix_len:1;
                ls_bit64 ctail = "（已被";
                ls_bit64 ctl = ls_strlen:ctail;
                ls_bit64 cend = "占用）";
                ls_bit64 cel = 9;
                ls_bit64 ctot = cm.len + ctl + cy_owner_len + cel;
                ls_bit64 cfull = ls_alloc:(ctot + 1);
                ls_memcpy:cfull,src:cm.ptr,n:cm.len;
                ls_memcpy:(cfull + cm.len),src:ctail,n:ctl;
                ls_memcpy:(cfull + cm.len + ctl),src:cy_owner_ptr,n:cy_owner_len;
                ls_memcpy:(cfull + cm.len + ctl + cy_owner_len),src:cend,n:cel;
                ls_bit64 _cl = get_ast_line:p,id:d;
                ls_bit64 _cc = get_ast_col:p,id:d;
                sema_add_error:s,line:_cl,col:_cc,msg_ptr:cfull,msg_len:ctot;
            };
            or (cy_conflict != 1) {
                symtab_insert:st,kind:SYM_CONST,name_ptr:vname_ptr,name_len:vname_len,node:d,type_node:0,const_val:vval,has_const:1;
            };
        };
    };

    return 0;
}


open ls_bit64 check_typedef_decl:(Parser*)p,st:(SymTab*)st,d:(ls_bit64)d{
    ls_bit64 alias_ptr = get_ast_name_ptr:p,id:d;
    ls_bit64_size alias_len = get_ast_name_len:p,id:d;
    ls_bit64 base = get_ast_child1:p,id:d;
    symtab_insert:st,kind:SYM_TYPE,name_ptr:alias_ptr,name_len:alias_len,node:d,type_node:base,const_val:0,has_const:0;
    return 0;
}


// ============================================================
// ★ 2026-12-11（阶段2：对齐 C 版 sema 枚举规则）
//   返回约定：字符串统一用 (ptr,len) 二元组，ptr==0 表示「无」。
// ============================================================

// name 是否是 bitSort 类型名（符号是 SYM_TYPE 且 AST 节点是 AST_ENUM_DECL）
ls_bit64 sema_is_enum_type_name:(Sema*)s,p:(Parser*)p,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len{
    or (name_ptr == 0) { return 0; };
    SymTab *st = s.st;
    ls_bit64_symbol j = symtab_lookup:st,name_ptr:name_ptr,name_len:name_len;
    or (j >= st.n_syms) { return 0; };
    ls_bit64 sk[] = st.sym_kind;
    or (sk[j] != SYM_TYPE) { return 0; };
    ls_bit64 sn[] = st.sym_node;
    ls_bit64 node = sn[j];
    or (node == 0) { return 0; };
    ls_bit64 nk = get_ast_kind:p,id:node;
    or (nk == AST_ENUM_DECL) { return 1; };
    return 0;
}

// 取枚举底层整数类型：优先显式 base_type（child1），否则按成员最大值推断宽度。
//   返回状态：2 = 显式类型（写回 out_ptr/out_len）；1 = 无显式类型需推断（写回推断宽度 out_w）；0 = 不是枚举
//   出参：out_ptr/out_len 显式类型名；out_w 推断宽度字节数
ls_bit64 sema_enum_underlying_type:(Sema*)s,p:(Parser*)p,enum_ptr:(ls_bit64)enum_ptr,enum_len:(ls_bit64)enum_len,out_ptr:(ls_bit64*)out_ptr,out_len:(ls_bit64*)out_len,out_w:(ls_bit64*)out_w{
    out_ptr[0] = 0;
    out_len[0] = 0;
    out_w[0] = 0;
    SymTab *st = s.st;
    ls_bit64_symbol j = symtab_lookup:st,name_ptr:enum_ptr,name_len:enum_len;
    or (j >= st.n_syms) { return 0; };
    ls_bit64 sk[] = st.sym_kind;
    or (sk[j] != SYM_TYPE) { return 0; };
    ls_bit64 sn[] = st.sym_node;
    ls_bit64 node = sn[j];
    or (node == 0) { return 0; };
    ls_bit64 nk = get_ast_kind:p,id:node;
    or (nk != AST_ENUM_DECL) { return 0; };
    // 显式底层类型：child1 是 AST_TYPE 节点
    ls_bit64 bt = get_ast_child1:p,id:node;
    or (bt != 0) {
        ls_bit64 btk = get_ast_kind:p,id:bt;
        or (btk == AST_TYPE) {
            ls_bit64 bp = get_ast_name_ptr:p,id:bt;
            ls_bit64 bl = get_ast_name_len:p,id:bt;
            or (bp != 0) { out_ptr[0] = bp; out_len[0] = bl; return 2; };
        };
    };
    // 无显式类型 → 按成员最大值推断宽度（字节）
    ls_bit64 n = ast_child_count:p,id:node;
    ls_bit64 i = 0;
    ls_bit64 maxv = 0;
    loop (; i < n ; i = i + 1 ;0;) {
        ls_bit64 v = ast_child:p,id:node,i:i;
        ls_bit64 vv = get_ast_int:p,id:v;
        or (vv > maxv) { maxv = vv; };
    };
    ls_bit64 w = 8;
    or (maxv <= 255) { w = 1; } or (maxv <= 65535) { w = 2; } or (maxv <= 4294967295) { w = 4; } or (1) { w = 8; };
    out_w[0] = w;
    return 1;
}

// 常量名若是某 bitSort 的成员 → 返回所属 bitSort（写 out_ptr/out_len，返回 1）；否则 0。
//   枚举成员以 SYM_CONST 登记，sym_node 存所属 enum decl 的 AST id。
ls_bit64 sema_enum_type_of_const:(Sema*)s,p:(Parser*)p,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,out_ptr:(ls_bit64*)out_ptr,out_len:(ls_bit64*)out_len{
    out_ptr[0] = 0;
    out_len[0] = 0;
    or (name_ptr == 0) { return 0; };
    SymTab *st = s.st;
    ls_bit64_symbol j = symtab_lookup:st,name_ptr:name_ptr,name_len:name_len;
    or (j >= st.n_syms) { return 0; };
    ls_bit64 sk[] = st.sym_kind;
    or (sk[j] != SYM_CONST) { return 0; };
    ls_bit64 sn[] = st.sym_node;
    ls_bit64 node = sn[j];
    or (node == 0) { return 0; };
    ls_bit64 k = get_ast_kind:p,id:node;
    or (k != AST_ENUM_DECL) { return 0; };
    out_ptr[0] = get_ast_name_ptr:p,id:node;
    out_len[0] = get_ast_name_len:p,id:node;
    return 1;
}

// 表达式若是枚举（仅处理 IDENT：枚举成员常量 → 所属 bitSort；枚举变量 → 其类型是 bitSort）
//   写 out_ptr/out_len，返回 1；否则 0。
ls_bit64 sema_expr_enum_type:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id,out_ptr:(ls_bit64*)out_ptr,out_len:(ls_bit64*)out_len{
    out_ptr[0] = 0;
    out_len[0] = 0;
    or (id == 0) { return 0; };
    ls_bit64 ek = get_ast_kind:p,id:id;
    or (ek != AST_IDENT) { return 0; };
    ls_bit64 np = get_ast_name_ptr:p,id:id;
    ls_bit64 nl = get_ast_name_len:p,id:id;
    or (np == 0) { return 0; };
    // ① 枚举成员常量
    or (sema_enum_type_of_const:s,p:p,name_ptr:np,name_len:nl,out_ptr:out_ptr,out_len:out_len) { return 1; };
    // ② 枚举变量：查符号的类型节点（AST_TYPE）名字是否 bitSort 名
    SymTab *st = s.st;
    ls_bit64_symbol j = symtab_lookup:st,name_ptr:np,name_len:nl;
    or (j >= st.n_syms) { return 0; };
    ls_bit64 stn2[] = st.sym_type_node;
    ls_bit64 tnode = stn2[j];
    or (tnode == 0) { return 0; };
    or (tnode >= p.ast_count) { return 0; };
    ls_bit64 tnk = get_ast_kind:p,id:tnode;
    or (tnk != AST_TYPE) { return 0; };
    ls_bit64 tynp = get_ast_name_ptr:p,id:tnode;
    ls_bit64 tynl = get_ast_name_len:p,id:tnode;
    or (tynp == 0) { return 0; };
    or (sema_is_enum_type_name:s,p:p,name_ptr:tynp,name_len:tynl) {
        out_ptr[0] = tynp;
        out_len[0] = tynl;
        return 1;
    };
    return 0;
}

// ★ 2026-12-11（阶段2）：调用传参枚举专项检查。
//   返回 1 = 命中枚举（已判定并报错或放行），调用方跳过通用 type_compat。
//   返回 0 = 与枚举无关，调用方走常规 type_compat。
//   规则（对齐 C 版）：
//     枚举→枚举：同一 bitSort 才可；
//     枚举→整数形参：枚举底层类型 == 形参类型；
//     整数→枚举形参：形参底层类型 == 实参类型；
//     否则报「枚举数据类型不匹配」。
ls_bit64 enum_call_arg_check:(Sema*)s,p:(Parser*)p,param_ts:(TypeStr*)param_ts,arg_node:(ls_bit64)arg_node{
    ls_bit64 eap = 0;
    ls_bit64 eal = 0;
    ls_bit64 arg_is_enum = sema_expr_enum_type:s,p:p,id:arg_node,out_ptr:(&eap),out_len:(&eal);
    ls_bit64 pp = param_ts.ptr;
    ls_bit64 pl = param_ts.len;
    ls_bit64 par_is_enum = sema_is_enum_type_name:s,p:p,name_ptr:pp,name_len:pl;
    or (arg_is_enum == 0 && par_is_enum == 0) { return 0; };

    ls_bit64 ok = 0;

    // ① 枚举 → 枚举：同一 bitSort
    or (arg_is_enum == 1 && par_is_enum == 1) {
        or (eal == pl) {
            or ((str_eq:eap,len:eal,lit:pp,lit_len:pl) == 1) { ok = 1; };
        };
    };
    // ② 枚举 → 整数形参：枚举底层 == 形参类型
    or (arg_is_enum == 1 && par_is_enum == 0) {
        ls_bit64 uptr2 = 0;
        ls_bit64 ulen2 = 0;
        ls_bit64 uw2 = 0;
        ls_bit64 st2a = sema_enum_underlying_type:s,p:p,enum_ptr:eap,enum_len:eal,out_ptr:(&uptr2),out_len:(&ulen2),out_w:(&uw2);
        or (st2a == 2) {
            or (ulen2 == pl) {
                or ((str_eq:uptr2,len:ulen2,lit:pp,lit_len:pl) == 1) { ok = 1; };
            };
        } or (st2a == 1) {
            ls_bit64 lit_ptr2 = 0;
            ls_bit64 lit_len2 = 0;
            or (uw2 == 1) { lit_ptr2 = as_lit:"ls_bit8"; lit_len2 = 7; }
            or (uw2 == 2) { lit_ptr2 = as_lit:"ls_bit16"; lit_len2 = 8; }
            or (uw2 == 4) { lit_ptr2 = as_lit:"ls_bit32"; lit_len2 = 8; }
            or (uw2 == 8) { lit_ptr2 = as_lit:"ls_bit64"; lit_len2 = 8; };
            or (lit_len2 == pl) {
                or ((str_eq:lit_ptr2,len:lit_len2,lit:pp,lit_len:pl) == 1) { ok = 1; };
            };
        };
    };
    // ③ 整数 → 枚举形参：形参底层 == 实参类型
    //   ★ 2026-12-11：暂不在此分支调用 check_expr 递归（避免与 check_call 互递归 → 栈溢出）。
    //   整数→枚举形参直接交回通用 type_compat 处理。
    or (arg_is_enum == 0 && par_is_enum == 1) {
        return 0;
    };

    or (ok == 0) {
        ls_bit64 _hel = get_ast_line:p,id:arg_node;
        ls_bit64 _hec = get_ast_col:p,id:arg_node;
        ls_bit64 _hem = as_lit:"枚举数据类型不匹配";
        sema_add_error:s,line:_hel,col:_hec,msg_ptr:_hem,msg_len:27;
    };
    return 1;
}


open ls_bit64 check_func_decl_s1:(Sema*)s,p:(Parser*)p,st:(SymTab*)st,d:(ls_bit64)d,is_main:(ls_bit64)is_main{
    ls_bit64 name_ptr = get_ast_name_ptr:p,id:d;
    ls_bit64_size name_len = get_ast_name_len:p,id:d;

    // ★ 2026-12-13（修 BUG-1 私有可见性，方案C）：
    //   全部函数都注册（本模块自己的函数体要能解析到），但记录「定义模块」+「对外可见」标记。
    //   调用解析处筛：vis==1（open/extern）或 module==当前模块 才允许调用。
    //   对齐 C 版 sema.c：dep 的私有函数不对外，但模块内部可调。
    ls_bit64 fflags0 = get_ast_flags:p,id:d;
    ls_bit64 f_open0 = (fflags0 & AST_FLAG_FUNC_IS_OPEN) / AST_FLAG_FUNC_IS_OPEN;
    ls_bit64 f_ext0  = (fflags0 & AST_FLAG_FUNC_IS_EXTERN) / AST_FLAG_FUNC_IS_EXTERN;
    ls_bit64 decl_vis = 0;
    or (f_open0 == 1 || f_ext0 == 1) { decl_vis = 1; };
    or (is_main == 1) { decl_vis = 1; };   // 主模块（入口）自有函数整体可见（无外部导入者）
    ls_bit64 new_is_fwd0 = 0;
    or ((fflags0 & AST_FLAG_FUNC_IS_FORWARD) != 0) { new_is_fwd0 = 1; };

    ls_bit64_symbol existing = symtab_lookup_global:st,name_ptr:name_ptr,name_len:name_len;
    or (existing < st.n_syms) {
        ls_bit64 sk[] = st.sym_kind;
        ls_bit64 *smd0[] = st.sym_module;
        or (sk[existing] == SYM_FUNC && smd0[existing] != st.cur_module) {
            // ★ 2026-12-18（对齐 C 版 sema.c 6150 / 319·320·323）：
            //   不同模块的同名函数，C 版只在「两边都是 open/extern 且两边都不是前向」
            //   时判「函数重复定义」。私有函数（vis==0）符号名带模块前缀，天然隔离；
            //   extern 声明（无体，用于跨模块调用）允许多处重复声明（前向+前向）。
            //   ★ 2026-12-18（修）：只在「主模块」这一遍做重复判定 ——
            //     自举版会逐个依赖模块做 check_module_decls，C 版只检主模块。
            //     依赖模块之间（如 ls_platform 的 extern + ls_platform_x86_64_macos 的
            //     open 定义）本就允许「声明 + 定义」共存，不该在这里判重。
            ls_bit64 svs0[] = st.sym_vis;
            ls_bit64 sn0[] = st.sym_node;
            ls_bit64 on0 = sn0[existing];
            ls_bit64 old_fwd0 = 0;
            ls_bit64 old_ext0 = 0;
            or (on0 != 0) {
                ls_bit64 ofl0 = get_ast_flags:p,id:on0;
                or ((ofl0 & AST_FLAG_FUNC_IS_FORWARD) != 0) { old_fwd0 = 1; };
                or ((ofl0 & AST_FLAG_FUNC_IS_EXTERN) != 0) { old_ext0 = 1; };
            };
            // ★ 2026-12-18 对齐 C 版：dep 的 open/extern 都注册进同一张全局表，
            //   主模块再写同名声明（extern 在 C 版里不算「前向」）就撞表
            //   → 报「函数重复定义」（C 版即 !old_is_forward && !new_is_forward）。
            //   只有主模块这一遍判；dep 之间（比如 ls_platform 的 extern 与
            //   ls_platform_x86_64 的 open 定义）C 版不互相比，这里也不判。
            or (s.cur_is_main == 1 && decl_vis == 1 && svs0[existing] == 1 &&
                new_is_fwd0 == 0 && old_fwd0 == 0) {
                ls_bit64 _erl3 = get_ast_line:p,id:d;
                ls_bit64 _erc3 = get_ast_col:p,id:d;
                ls_bit64 _frp3 = "函数重复定义 '";
                ls_bit64 _frs3 = "'";
                ErrMsg *_fre3 = make_err_msg:p,prefix_ptr:_frp3,prefix_len:19,name_ptr:name_ptr,name_len:name_len,suffix_ptr:_frs3,suffix_len:1;
                sema_add_error:s,line:_erl3,col:_erc3,msg_ptr:_fre3.ptr,msg_len:_fre3.len;
                return 0;
            };
            return 0;
        };
        or (sk[existing] == SYM_FUNC) {
            // ★ 2026-12-16（对齐 C 版 sema.c:6150）：同名函数的前向/定义组合判定
            //   前向+定义 → 用定义替换；定义+前向、前向+前向 → 允许；
            //   定义+定义 → 返回类型名相同报「函数重复定义」，不同报「返回类型歧义」
            ls_bit64 snode_old[] = st.sym_node;
            ls_bit64 old_node = snode_old[existing];
            ls_bit64 old_is_fwd = 0;
            ls_bit64 new_is_fwd = 0;
            or ((fflags0 & AST_FLAG_FUNC_IS_FORWARD) != 0) { new_is_fwd = 1; };
            or (old_node != 0) {
                ls_bit64 ofl = get_ast_flags:p,id:old_node;
                or ((ofl & AST_FLAG_FUNC_IS_FORWARD) != 0) { old_is_fwd = 1; };
            };
            or (old_is_fwd == 1 && new_is_fwd == 0) {
                // 前向 + 定义：用定义替换旧节点
                snode_old[existing] = d;
            } or (old_is_fwd == 0 && new_is_fwd == 1) {
                // 定义 + 前向：忽略
            } or (old_is_fwd == 1 && new_is_fwd == 1) {
                // 前向 + 前向：允许
            } or (1) {
                // 定义 + 定义：按 ret_type 名字比较
                ls_bit64 oty = 0;
                ls_bit64 nty = 0;
                or (old_node != 0) { oty = get_ast_child3:p,id:old_node; };
                nty = get_ast_child3:p,id:d;
                ls_bit64 otp = 0;
                ls_bit64 otl = 0;
                ls_bit64 ntp = 0;
                ls_bit64 ntl = 0;
                or (oty != 0 && (get_ast_kind:p,id:oty) == AST_TYPE) {
                    otp = get_ast_name_ptr:p,id:oty;
                    otl = get_ast_name_len:p,id:oty;
                };
                or (nty != 0 && (get_ast_kind:p,id:nty) == AST_TYPE) {
                    ntp = get_ast_name_ptr:p,id:nty;
                    ntl = get_ast_name_len:p,id:nty;
                };
                ls_bit64 same_ret = 0;
                or (otl > 0 && otl == ntl) {
                    ls_bit64 _cres = str_eq:otp,len:otl,lit:ntp,lit_len:ntl;
                    or (_cres == 1) { same_ret = 1; };
                };
                ls_bit64 _erl = get_ast_line:p,id:d;
                ls_bit64 _erc = get_ast_col:p,id:d;
                or (same_ret == 1) {
                    ls_bit64 _frp = "函数重复定义 '";
                    ls_bit64 _frs = "'";
                    ErrMsg *_fre = make_err_msg:p,prefix_ptr:_frp,prefix_len:19,name_ptr:name_ptr,name_len:name_len,suffix_ptr:_frs,suffix_len:1;
                    sema_add_error:s,line:_erl,col:_erc,msg_ptr:_fre.ptr,msg_len:_fre.len;
                } or (1) {
                    ls_bit64 _rrp = "返回类型歧义 '";
                    ls_bit64 _rrs = "'";
                    ErrMsg *_rre = make_err_msg:p,prefix_ptr:_rrp,prefix_len:19,name_ptr:name_ptr,name_len:name_len,suffix_ptr:_rrs,suffix_len:1;
                    sema_add_error:s,line:_erl,col:_erc,msg_ptr:_rre.ptr,msg_len:_rre.len;
                };
            };
            // ★ 2026-12-13（修 BUG：open 前向声明被私有声明抢先）：
            //   同名函数已注册（可能是前向声明）；若本次是 open/extern，升级可见性。
            or (decl_vis == 1) {
                ls_bit64 svsU[] = st.sym_vis;
                ls_bit64 smdU[] = st.sym_module;
                svsU[existing] = 1;
                smdU[existing] = st.cur_module;
            };
            return 0;
        };
    };

    symtab_insert:st,kind:SYM_FUNC,name_ptr:name_ptr,name_len:name_len,node:d,type_node:0,const_val:0,has_const:0;
    // 用本地 Parser 算参数个数并存入符号表（避免跨模块时用他人的 AST id 数参数）
    ls_bit64 n_ch = ast_child_count:p,id:d;
    ls_bit64 cp = 0;
    ls_bit64 kp = 0;
    loop (; kp < n_ch ; kp = kp + 1 ;0;) {
        ls_bit64 cc = ast_child:p,id:d,i:kp;
        or ((get_ast_kind:p,id:cc) == AST_PARAM) { cp = cp + 1; };
    };
    // 找到刚插入的符号（全局最后一条同名）回填
    ls_bit64_symbol fi = symtab_lookup_global:st,name_ptr:name_ptr,name_len:name_len;
    or (fi < st.n_syms) {
        ls_bit64 spc2[] = st.sym_param_count;
        spc2[fi] = cp;
        // 方案C：记录定义模块 + 对外可见性
        ls_bit64 smd2[] = st.sym_module;
        ls_bit64 svs2[] = st.sym_vis;
        smd2[fi] = st.cur_module;
        svs2[fi] = decl_vis;
    };
    return 0;
}


// ============================================================
// ★ 2026-12-16（对齐 C 版 sema.c：stmt_always_exits / body_has_stop_or）
//   非 ls_void 函数的「全路径 return」判据，比 body_has_return 准：
//   `ls_bit64 f(x){ or (x){ return 1; }; }` 体内有 return 但 x=0 掉尾 → 必须报错
// ============================================================

// body_has_stop_or：体内有没有 stop_or（只结束 or 链，不离开函数）
ls_bit64 body_has_stop_or:(Parser*)p,node:(ls_bit64)node{
    or (node == 0) { return 0; };
    ls_bit64 kind = get_ast_kind:p,id:node;
    or (kind == AST_STOP_OR) { return 1; };
    or (kind == AST_BLOCK) {
        ls_bit64 n = ast_child_count:p,id:node;
        ls_bit64 i = 0;
        ls_bit64 hit = 0;
        loop (; i < n ; i = i + 1 ;0;) {
            ls_bit64 _hv414 = ast_child:p,id:node,i:i;
            or (hit == 0 && (body_has_stop_or:p,node:_hv414) == 1) { hit = 1; };
        };
        or (hit == 1) { return 1; };
        return 0;
    };
    or (kind == AST_IF) {
        ls_bit64 _hv415 = get_ast_child2:p,id:node;
        or ((body_has_stop_or:p,node:_hv415) == 1) { return 1; };
        ls_bit64 _hv416 = get_ast_child3:p,id:node;
        or ((body_has_stop_or:p,node:_hv416) == 1) { return 1; };
        return 0;
    };
    or (kind == AST_OR_CHAIN) {
        ls_bit64 n2 = ast_child_count:p,id:node;
        ls_bit64 i2 = 0;
        ls_bit64 hit2 = 0;
        loop (; i2 < n2 ; i2 = i2 + 1 ;0;) {
            ls_bit64 _hv417 = ast_child:p,id:node,i:i2;
            or (hit2 == 0 && (body_has_stop_or:p,node:_hv417) == 1) { hit2 = 1; };
        };
        or (hit2 == 1) { return 1; };
        return 0;
    };
    or (kind == AST_OR_BRANCH) {
        ls_bit64 _hv418 = get_ast_child2:p,id:node;
        return body_has_stop_or:p,node:_hv418;
    };
    return 0;
}

// stmt_always_exits：这条语句是否必然离开函数
ls_bit64 stmt_always_exits:(Parser*)p,node:(ls_bit64)node{
    or (node == 0) { return 0; };
    ls_bit64 kind = get_ast_kind:p,id:node;
    or (kind == AST_RETURN) { return 1; };
    or (kind == AST_RETURN_CONTRACT) { return 1; };
    or (kind == AST_BLOCK) {
        ls_bit64 n = ast_child_count:p,id:node;
        or (n <= 0) { return 0; };
        ls_bit64 i = 0;
        ls_bit64 hit = 0;
        loop (; i < n ; i = i + 1 ;0;) {
            ls_bit64 _hv419 = ast_child:p,id:node,i:i;
            or (hit == 0 && (stmt_always_exits:p,node:_hv419) == 1) { hit = 1; };
        };
        return hit;
    };
    or (kind == AST_IF) {
        ls_bit64 els = get_ast_child3:p,id:node;
        or (els == 0) { return 0; };
        ls_bit64 th = get_ast_child2:p,id:node;
        or ((stmt_always_exits:p,node:th) != 1) { return 0; };
        return stmt_always_exits:p,node:els;
    };
    or (kind == AST_OR_CHAIN) {
        // 有 stop_or 的链不算（stop_or 只结束链，不离开函数）
        ls_bit64 n2 = ast_child_count:p,id:node;
        ls_bit64 i2 = 0;
        ls_bit64 has_stop = 0;
        loop (; i2 < n2 ; i2 = i2 + 1 ;0;) {
            ls_bit64 _hv420 = ast_child:p,id:node,i:i2;
            or (has_stop == 0 && (body_has_stop_or:p,node:_hv420) == 1) { has_stop = 1; };
        };
        or (has_stop == 1) { return 0; };
        // 有兜底臂（条件恒真的字面量）且该臂必然离开 → 整链必然离开
        ls_bit64 i3 = 0;
        ls_bit64 hit3 = 0;
        loop (; i3 < n2 ; i3 = i3 + 1 ;0;) {
            ls_bit64 br = ast_child:p,id:node,i:i3;
            or (hit3 == 0 && (get_ast_kind:p,id:br) == AST_OR_BRANCH) {
                ls_bit64 cond = get_ast_child1:p,id:br;
                ls_bit64 body = get_ast_child2:p,id:br;
                or (cond != 0 && (get_ast_kind:p,id:cond) == AST_INT_LIT) {
                    ls_bit64 cv = get_ast_int:p,id:cond;
                    or (cv != 0 && (stmt_always_exits:p,node:body) == 1) { hit3 = 1; };
                };
            };
        };
        return hit3;
    };
    return 0;
}


// body_has_return：递归扫描函数体，是否存在 AST_RETURN。
// 用于「ls_void 函数不能 return / 非 ls_void 函数必须 return」的整体校验。
ls_bit64 body_has_return:(Parser*)p,node:(ls_bit64)node{
    or (node == 0) { return 0; };
    ls_bit64 kind = get_ast_kind:p,id:node;
    or (kind == AST_RETURN) { return 1; };
    or (kind == AST_RETURN_CONTRACT) { return 1; };
    or (kind == AST_BLOCK) {
        ls_bit64 n = ast_child_count:p,id:node;
        ls_bit64 i = 0;
        ls_bit64 hit = 0;
        loop (; i < n ; i = i + 1 ;0;) {
            ls_bit64 _hv404 = ast_child:p,id:node,i:i;
            or (hit == 0 && (body_has_return:p,node:_hv404) == 1) { hit = 1; };
        };

        or (hit == 1) { return 1; };
        return 0;
    };
    or (kind == AST_IF) {
        ls_bit64 _hv405 = get_ast_child1:p,id:node;
        or ((body_has_return:p,node:_hv405) == 1) { return 1; };
        ls_bit64 _hv406 = get_ast_child2:p,id:node;
        or ((body_has_return:p,node:_hv406) == 1) { return 1; };
        ls_bit64 _hv407 = get_ast_child3:p,id:node;
        or ((body_has_return:p,node:_hv407) == 1) { return 1; };
        return 0;
    };
    or (kind == AST_FOR) {
        ls_bit64 n2 = ast_child_count:p,id:node;
        ls_bit64 i2 = 0;
        ls_bit64 hit2 = 0;
        loop (; i2 < n2 ; i2 = i2 + 1 ;0;) {
            ls_bit64 _hv408 = ast_child:p,id:node,i:i2;
            or (hit2 == 0 && (body_has_return:p,node:_hv408) == 1) { hit2 = 1; };
        };

        or (hit2 == 1) { return 1; };
        return 0;
    };
    or (kind == AST_OR_CHAIN) {
        ls_bit64 n3 = ast_child_count:p,id:node;
        ls_bit64 i3 = 0;
        ls_bit64 hit3 = 0;
        loop (; i3 < n3 ; i3 = i3 + 1 ;0;) {
            ls_bit64 _hv409 = ast_child:p,id:node,i:i3;
            or (hit3 == 0 && (body_has_return:p,node:_hv409) == 1) { hit3 = 1; };
        };

        or (hit3 == 1) { return 1; };
        return 0;
    };
    // OR_BRANCH：child1 = cond，child2 = body。C 侧只扫 body，这里同样只看 body。
    or (kind == AST_OR_BRANCH) {
        ls_bit64 _hv79 = get_ast_child2:p,id:node;
        return body_has_return:p,node:_hv79;
    };
    return 0;
}

// ============================================================
// ★ 2026-12-04（报错飘移修复，与 C 侧 find_fallthrough_stmt 对齐）：
//   非 void 函数缺兜底 return 时，找到「最后一条不必然离开函数」的语句，
//   把错误定位到它本身（or 链 → `or` 关键字行），而不是签名行/函数尾 `}`。
//   纯定位用途，不改任何生成结果。
// ============================================================
// 定位函数体里「最后一条不必然离开」的语句，返回其 AST id（找不到返回 0）
ls_bit64 find_fallthrough_stmt:(Parser*)p,node:(ls_bit64)node{
    or (node == 0) { return 0; };
    ls_bit64 kind = get_ast_kind:p,id:node;
    or (kind == AST_BLOCK) {
        ls_bit64 n = ast_child_count:p,id:node;
        or (n <= 0) { return 0; };
        ls_bit64 i = 0;
        loop (; i < n ; i = i + 1 ;0;) {
            ls_bit64 _hv410 = ast_child:p,id:node,i:i;
            or ((stmt_always_exits:p,node:_hv410) == 1) { return 0; };
        };
        // 最后一条语句本身是否必然离开？不必然 → 递归（BLOCK 内层再钻），
        // 否则（必然离开）上面的循环已 return 0。
        ls_bit64 last = ast_child:p,id:node,i:(n - 1);
        ls_bit64 inner = find_fallthrough_stmt:p,node:last;
        or (inner != 0) { return inner; };
        return last;
    };
    or (kind == AST_IF) { return node; };
    or (kind == AST_OR_CHAIN) { return node; };
    return node;
}


// ============================================================
// v3.1 strict-contract 规则 A/B（对齐 C 侧 sema.c / 生产侧 main.ls / 自举侧 main_ls）
//   规则 A：open + 有参数 → 必须有 函数契约 @f(...) OR 返回契约 return @(P);
//   规则 B：open + 非 ls_void → 必须有 返回契约 return @(P);
//   ⚠️ 默认关（g_contract_strict = 0，存量契约未补齐），仅 --strict-contract 开启。
//   ⚠️ 与 C 侧的差别：连山有 ast_child / ast_child_count 通用访问器，
//      直接遍历 children 即可，不需要按 kind 手写 switch。
//   ★★ 血泪坑（docs/DEV_NOTES.md 2026-11-15 坑 1）：递归函数**不能传指针输出参数**，
//      递归下去指针失效为 0 → SIGSEGV。改成「返回位标志」。
// ============================================================
ls_bit64 contract_scan_in_body:(Parser*)p,node:(ls_bit64)node{
    or (node == 0) { return 0; };
    ls_bit64 hit = 0;
    ls_bit64 k = get_ast_kind:p,id:node;
    or (k == AST_CALL_CONTRACT)   { hit = hit | 1; };   // bit0 = 函数契约
    or (k == AST_RETURN_CONTRACT) { hit = hit | 2; };   // bit1 = 返回契约
    ls_bit64 n = ast_child_count:p,id:node;
    ls_bit64 i = 0;
    loop (; i < n ; i = i + 1;) {
        ls_bit64 _hv81 = ast_child:p,id:node,i:i;
        hit = hit | contract_scan_in_body:p,node:_hv81;
    };

    ls_bit64 _hv82 = get_ast_child1:p,id:node;
    hit = hit | contract_scan_in_body:p,node:_hv82;
    ls_bit64 _hv83 = get_ast_child2:p,id:node;
    hit = hit | contract_scan_in_body:p,node:_hv83;
    ls_bit64 _hv84 = get_ast_child3:p,id:node;
    hit = hit | contract_scan_in_body:p,node:_hv84;
    return hit;
}


// ★ 2026-12-02：取函数节点上的 ENSURE: 返回契约条件 AST id（无则 0）
//   ENSURE 节点存在 FUNC_DECL 的 child4（ast_set_child4，不占参数列表）
ls_bit64 get_ensure_cond:(Parser*)p,fid:(ls_bit64)fid{
    ls_bit64 en = get_ast_child4:p,id:fid;
    or (en == 0 || (get_ast_kind:p,id:en) != AST_ENSURE_COND) { return 0; };
    return get_ast_child1:p,id:en;
}

// ★ 2026-12-03（对齐 C 版 check_contract_cond_syms）：
//   契约条件里调用的函数必须已声明。连山版没有 kind 过滤的 lookup，
//   用 symtab_lookup（任意 kind）近似，命中即认为「可见」。
ls_bit64 check_contract_cond_syms:(Sema*)s,p:(Parser*)p,n:(ls_bit64)n{
    or (n == 0) { return 0; };
    ls_bit64 k = get_ast_kind:p,id:n;
    or (k == AST_CALL) {
        ls_bit64 callee = get_ast_child1:p,id:n;
        or (callee != 0 && (get_ast_kind:p,id:callee) == AST_IDENT) {
            ls_bit64 cnp = get_ast_name_ptr:p,id:callee;
            ls_bit64 cnl = get_ast_name_len:p,id:callee;
            SymTab *stp = s.st;
            ls_bit64_symbol hit = symtab_lookup:stp,name_ptr:cnp,name_len:cnl;
            ls_bit64 nsyms = stp.n_syms;
            or (hit >= nsyms) {
                ls_bit64 _hv3 = get_ast_line:p,id:callee;
                ls_bit64 _hv4 = get_ast_col:p,id:callee;
                ls_bit64 _hv143 = as_lit:"契约条件里调用了未声明的函数";
                sema_add_error:s,line:_hv3,col:_hv4,msg_ptr:_hv143,msg_len:45;
            };
        };
        ls_bit64 nc = ast_child_count:p,id:n;
        ls_bit64 ic = 1;
        loop (; ic < nc ; ic = ic + 1 ;0;) {
            ls_bit64 _hv85 = ast_child:p,id:n,i:ic;
            check_contract_cond_syms:s,p:p,n:_hv85;
        };

        return 0;
    };
    or (k == AST_BINARY) {
        ls_bit64 _hv86 = get_ast_child1:p,id:n;
        check_contract_cond_syms:s,p:p,n:_hv86;
        ls_bit64 _hv87 = get_ast_child2:p,id:n;
        check_contract_cond_syms:s,p:p,n:_hv87;
        return 0;
    };
    or (k == AST_UNARY || k == AST_DEREF || k == AST_ADDR || k == AST_CAST) {
        ls_bit64 _hv88 = get_ast_child1:p,id:n;
        check_contract_cond_syms:s,p:p,n:_hv88;
        return 0;
    };
    return 0;
}

// ★ 2026-12-03（对齐 C 版 check_return 的 ENSURE 分支）：
//   ENSURE:cond —— 条件里不能有未声明名字；编译期可折叠为假 → 报错。
//   C 版在每次 return 都查（重复报），这里进函数体前查一次，结果等价。
ls_bit64 ensure_first_ident_id:(Parser*)p,n:(ls_bit64)n{
    ls_bit64 cur = n;
    loop (; cur != 0 ; ; ;) {
        ls_bit64 k = get_ast_kind:p,id:cur;
        or (k == AST_IDENT) { return cur; };
        or (k == AST_BINARY) { cur = get_ast_child1:p,id:cur; } or (1) {
            or (k == AST_UNARY || k == AST_DEREF || k == AST_ADDR || k == AST_CAST) {
                cur = get_ast_child1:p,id:cur;
            } or (1) {
                return 0;
            };
        };
    };
    return 0;
}

ls_bit64 ensure_ret_ident:(Parser*)p,en:(ls_bit64)en{
    or (en == 0) { return 0; };
    or ((get_ast_kind:p,id:en) != AST_ENSURE_COND) { return 0; };
    ls_bit64 id = get_ast_child1:p,id:en;
    return ensure_first_ident_id:p,n:id;
}

ls_bit64 check_ensure_cond:(Sema*)s,p:(Parser*)p,fid:(ls_bit64)fid{
    ls_bit64 cnd = get_ensure_cond:p,fid:fid;
    or (cnd == 0) { return 0; };
    ls_bit64 en = get_ast_child4:p,id:fid;
    ls_bit64 rid = ensure_ret_ident:p,en:en;
    or (rid != 0) {
        ls_bit64 rnp = get_ast_name_ptr:p,id:rid;
        ls_bit64 rnl = get_ast_name_len:p,id:rid;
        ls_bit64 clash = 0;
        ls_bit64 np2 = ast_child_count:p,id:fid;
        ls_bit64 pi2 = 0;
        loop (; pi2 < np2 ; pi2 = pi2 + 1 ;0;) {
            ls_bit64 pc2 = ast_child:p,id:fid,i:pi2;
            or ((get_ast_kind:p,id:pc2) == AST_PARAM) {
                ls_bit64 pp2 = get_ast_name_ptr:p,id:pc2;
                ls_bit64 pl2 = get_ast_name_len:p,id:pc2;
                or ((str_eq:pp2,len:pl2,lit:rnp,lit_len:rnl) == 1) { clash = 1; };
            };
        };
        or (clash == 1) {
            ls_bit64 _yq4 = as_lit:"ENSURE 返回协议只管返回值：'";
            ls_bit64 _yq5 = as_lit:"' 是形参名，形参请用 REQUIRE 声明";
            ErrMsg *emx = make_err_msg:p,prefix_ptr:_yq4,prefix_len:38,name_ptr:rnp,name_len:rnl,suffix_ptr:_yq5,suffix_len:44;
            ls_bit64 _xq403 = get_ast_col:p,id:rid;
            ls_bit64 _xq404 = get_ast_line:p,id:rid;
            sema_add_error:s,line:_xq404,col:_xq403,msg_ptr:emx.ptr,msg_len:emx.len;
        };
    };
    check_contract_cond_syms:s,p:p,n:cnd;
    // 编译期折叠：假 → 报错（空 EvalCtx：无参数常量）
    EvalCtx *ectx = ls_alloc:40;
    ectx.param_names = 0;
    ectx.param_name_lens = 0;
    ectx.param_const_vals = 0;
    ectx.n_params = 0;
    ls_bit64 v = 0;
    or ((eval_const_expr:s,p:p,id:cnd,ctx:ectx,out_val:(&v)) == 1) {
        or (v == 0) {
            ls_bit64 _hv5 = get_ast_line:p,id:cnd;
            ls_bit64 _hv6 = get_ast_col:p,id:cnd;
            ls_bit64 _hv144 = as_lit:"ENSURE 契约违反：返回条件编译期为假";
            sema_add_error:s,line:_hv5,col:_hv6,msg_ptr:_hv144,msg_len:50;
        };
    };
    return 0;
}

ls_bit64 check_strict_contract:(Sema*)s,p:(Parser*)p,fn_node:(ls_bit64)fn_node{
    or (g_contract_strict != 1) { return 0; };
    or (fn_node == 0 || (get_ast_kind:p,id:fn_node) != AST_FUNC_DECL) { return 0; };

    ls_bit64 flags = get_ast_flags:p,id:fn_node;
    ls_bit64 is_open = (flags & AST_FLAG_FUNC_IS_OPEN) / AST_FLAG_FUNC_IS_OPEN;
    or (is_open == 0) { return 0; };

    // 数参数
    ls_bit64 n = ast_child_count:p,id:fn_node;
    ls_bit64 n_params = 0;
    ls_bit64 i = 0;
    loop (; i < n ; i = i + 1;) {
        ls_bit64 c = ast_child:p,id:fn_node,i:i;
        or ((get_ast_kind:p,id:c) == AST_PARAM) { n_params = n_params + 1; };
        i = i + 0;
    };


    // 扫 body 里的契约节点
    ls_bit64 hit = 0;
    ls_bit64 body = get_ast_child2:p,id:fn_node;
    or (body != 0) { hit = contract_scan_in_body:p,node:body; };
    ls_bit64 has_call_c = hit & 1;
    ls_bit64 has_ret_c = (hit >> 1) & 1;
    // ★ 2026-12-02：ENSURE:P 等价旧「返回契约 return @(P);」；形参 REQUIRE 等价旧「函数契约」
    or ((get_ensure_cond:p,fid:fn_node) != 0) { has_ret_c = 1; };
    {
        ls_bit64 pi = 0;
        loop (; pi < n ; pi = pi + 1;) {
            ls_bit64 pc = ast_child:p,id:fn_node,i:pi;
            or ((get_ast_kind:p,id:pc) == AST_PARAM && (get_ast_op:p,id:pc) == AST_OP_REQUIRE) { has_call_c = 1; };
            pi = pi + 0;
        };
    }

    // 规则 A：open 有参数 → 必须有函数契约 OR 返回契约
    or (n_params > 0 && has_call_c == 0 && has_ret_c == 0) {
        ls_bit64 _hv7 = get_ast_line:p,id:fn_node;
        ls_bit64 _hv8 = get_ast_col:p,id:fn_node;
        ls_bit64 _hv145 = as_lit:"open 函数有参数时必须写函数契约 @被调函数(传参)";
        ls_bit64 _hv445 = as_lit:"open 函数有参数时必须写函数契约 @被调函数(传参)";
        ls_bit64 _hv355 = ls_strlen:_hv445;
        sema_add_error:s,line:_hv7,col:_hv8,msg_ptr:_hv145,msg_len:_hv355;
    };

    // 规则 B：open 非 ls_void → 必须有返回契约
    //   ★ 不能调 type_from_ast（坑 3：内部 malloc），直接读 name_ptr/len
    ls_bit64 ret_node = get_ast_child3:p,id:fn_node;
    or (ret_node != 0 && (get_ast_kind:p,id:ret_node) == AST_TYPE) {
        ls_bit64 rp = get_ast_name_ptr:p,id:ret_node;
        ls_bit64 rl = get_ast_name_len:p,id:ret_node;
        ls_bit64 is_void = 0;
        ls_bit64 _hv146 = as_lit:"void";
        or ((str_eq:rp,len:rl,lit:_hv146,lit_len:4) == 1) { is_void = 1; };
        ls_bit64 _hv147 = as_lit:"ls_void";
        or ((str_eq:rp,len:rl,lit:_hv147,lit_len:7) == 1) { is_void = 1; };
        or (is_void == 0 && has_ret_c == 0) {
            ls_bit64 _hv9 = get_ast_line:p,id:fn_node;
            ls_bit64 _hv10 = get_ast_col:p,id:fn_node;
            ls_bit64 _hv148 = as_lit:"open 非 ls_void 函数必须写返回契约 return @(条件);";
            ls_bit64 _hv446 = as_lit:"open 非 ls_void 函数必须写返回契约 return @(条件);";
            ls_bit64 _hv358 = ls_strlen:_hv446;
            sema_add_error:s,line:_hv9,col:_hv10,msg_ptr:_hv148,msg_len:_hv358;
        };
    };
    return 0;
}


open ls_bit64 check_func_body:(Sema*)s,p:(Parser*)p,d:(ls_bit64)d{
    /* ★ 2026-12-14（伪函数）：伪函数走独立编译路径，跳过常规 sema 函数体检查。
     *   （对齐 C 版 check_func 的 is_false_func 提前返回） */
    ls_bit64 ff_flags = get_ast_flags:p,id:d;
    or ((ff_flags & AST_FLAG_FUNC_IS_FALSE_FUNC) != 0) { return 0; };
    // 进函数 scope（depth=1）
    symtab_push_scope:s.st;
    // ★ 2026-12-04：记录本函数体符号起点（此时形参尚未插入 → 起点含形参）
    //   命名唯一性检查只在此下标之后查，天然不串到上一个函数。
    {
        SymTab *stc = s.st;
        s.cur_func_sym_start = stc.n_syms;
    }

    // ★ 2026-12-02：保存外层 ensure，登记本函数 ENSURE 契约（函数体/return 检查用）
    s.saved_ensure = s.cur_ensure_cond;
    s.cur_ensure_cond = get_ensure_cond:p,fid:d;
    // ★ 2026-12-03（对齐 C 版 check_return 的 ENSURE 分支）：
    //   ENSURE:cond 里出现未声明的名字 / 编译期可折叠为假 → 报错。
    //   C 版是在每个 return 里查（会重复报），这里在进函数体前查一次即可，
    //   结果等价且不刷屏。放在参数登记（下面 for 循环）之后，形参才可见。

    // ============================================================
    // v3.1（2026-11-11 爸爸定）：@EnterMust / @OutputEnsures 声明方式整体删除。
    // 规则 A/B/C/E（open 函数必须/禁止写旧契约）一并作废，契约只走 '@' 三种形态。
    // v2.0：登记当前函数节点（规则 18 用），函数体检查完恢复 0
    s.cur_func = d;

    // ★ v3.1 strict-contract 规则 A/B（对齐 main_ls / C 侧 check_strict_contract）
    //   放在参数收集之前：先判「契约写没写」，再建符号表。
    check_strict_contract:s,p:p,fn_node:d;

    // 收集参数（PARAM，depth=1）
    ls_bit64 n = ast_child_count:p,id:d;
    ls_bit64 i = 0;
    ls_bit64 n_pars = 0;
    loop (; i < n ; i = i + 1 ;0;) {
        ls_bit64 c2 = ast_child:p,id:d,i:i;
        or ((get_ast_kind:p,id:c2) == AST_PARAM) { n_pars = n_pars + 1; };
    };
    // ★ 2026-12-16（对齐 C 版 sema.c:4631）：形参个数上限 11，超了明确报错（防静默丢参）
    or (n_pars > 11) {
        ls_bit64 _pcl = get_ast_line:p,id:d;
        ls_bit64 _pcc = get_ast_col:p,id:d;
        ls_bit64 _pcm = as_lit:"形参个数 12 超过最大形参个数 11";
        sema_add_error:s,line:_pcl,col:_pcc,msg_ptr:_pcm,msg_len:45;
    };
    i = 0;
    loop (; i < n ; i = i + 1 ;0;) {
        ls_bit64 c = ast_child:p,id:d,i:i;
        or ((get_ast_kind:p,id:c) == AST_PARAM) {
            ls_bit64 pname_ptr = get_ast_name_ptr:p,id:c;
            ls_bit64_size pname_len = get_ast_name_len:p,id:c;
            ls_bit64 ptype = get_ast_child1:p,id:c;
            symtab_insert:s.st,kind:SYM_PARAM,name_ptr:pname_ptr,name_len:pname_len,node:c,type_node:ptype,const_val:0,has_const:0;
        };
    };


    // v2.0：契约类型声明形态的变量也入符号表（供函数体引用）
    {
        ls_bit64 *cf_s[] = p.func_req_start;
        ls_bit64 *cf_c[] = p.func_req_count;
        ls_bit64 *cf_tf[] = p.req_is_type_form;
        ls_bit64 *cf_ta[] = p.req_type_ast;
        ls_bit64 *cf_np[] = p.req_name_ptr;
        ls_bit64 *cf_nl[] = p.req_name_len;
        ls_bit64 cf_start = cf_s[d];
        ls_bit64 cf_cnt = cf_c[d];
        ls_bit64 cfi = 0;
        loop (; cfi < cf_cnt ; cfi = cfi + 1 ;0;) {
            ls_bit64 cf_idx = cf_start + cfi;
            or (cf_tf[cf_idx] == 1) {
                ls_bit64 cnp = cf_np[cf_idx];
                ls_bit64 cnl = cf_nl[cf_idx];
                ls_bit64 cta = cf_ta[cf_idx];
                or (cnp != 0) {
                    symtab_insert:s.st,kind:SYM_VAR,name_ptr:cnp,name_len:cnl,node:cta,type_node:cta,const_val:0,has_const:0;
                };
            };
        };

    }


    // S4: 拿返回类型
    ls_bit64 ret_node = get_ast_child3:p,id:d;
    TypeStr *fn_ret_ts = type_from_ast:p,st:s.st,type_node:ret_node;

    // 函数体
    ls_bit64 body = get_ast_child2:p,id:d;
    or (body != 0) {
        // ★ 新增（爸爸 2026-11-08 定）：返回类型与函数体必须成对
        //   - 返回 ls_void 的函数体内出现 return → 编译报错
        //   - 返回非 ls_void 的函数体内没有 return → 编译报错
        // ★ 2026-12-16（对齐 C 版 sema.c）：
        //   - ls_void 函数里 `return;`（裸 return）合法，可作早退（C 的 2026-11-22 放开）
        //   - 非 ls_void 函数：所有路径都要离开函数（stmt_always_exits），
        //     不是只查「体内有没有 return」——`or(x){return 1;} ` 只一条臂仍能掉尾 → 必须报错
        or (fn_ret_ts != 0) {
            ls_bit64 ret_is_void = 0;
            ls_bit64 _hv149 = as_lit:"ls_void";
            or ((str_eq:(fn_ret_ts.ptr),len:(fn_ret_ts.len),lit:_hv149,lit_len:7) == 1) { ret_is_void = 1; };
            ls_bit64 _hv150 = as_lit:"void";
            or ((str_eq:(fn_ret_ts.ptr),len:(fn_ret_ts.len),lit:_hv150,lit_len:4) == 1) { ret_is_void = 1; };
            ls_bit64 exits_all = stmt_always_exits:p,node:body;
            or (ret_is_void == 0 && exits_all == 0) {
                // 定位到最后一条不必然离开的语句（or 链 → `or` 行）
                ls_bit64 ffs = find_fallthrough_stmt:p,node:body;
                ls_bit64 e_line = get_ast_line:p,id:d;
                ls_bit64 e_col  = get_ast_col:p,id:d;
                or (ffs != 0) {
                    e_line = get_ast_line:p,id:ffs;
                    e_col  = get_ast_col:p,id:ffs;
                };
                ls_bit64 _hv152 = as_lit:"非 ls_void 函数并非所有路径都有 return（可能走到函数尾）";
                sema_add_error:s,line:e_line,col:e_col,msg_ptr:_hv152,msg_len:76;
            };
        };
        // ★ 2026-12-03：ENSURE 契约检查（参数已登记，名字可见）
        check_ensure_cond:s,p:p,fid:d;
        check_block:s,p:p,blk:body,fn_ret_ts:fn_ret_ts;   // ← 传 fn_ret_ts
    };

    // 弹出函数 scope
    symtab_pop_scope:s.st;
    // v2.0：离开函数体，清空当前函数登记（规则 18 不再误判）
    s.cur_func = 0;
    // ★ 2026-12-04：离开函数体，作废起点（防止跨函数串号）
    s.cur_func_sym_start = 0 - 1;
    return 0;
}


ls_bit64 check_block:(Sema*)s,p:(Parser*)p,blk:(ls_bit64)blk,fn_ret_ts:(TypeStr*)fn_ret_ts{
    // ★ 2026-12-04（对齐 C 版 check_block）：块不再新开作用域。
    //   整个函数体共用一个作用域 → 无论嵌套多少层，名字都不许重名。
    //   作用域由 check_func_body 统一 push/pop，这里只管走语句。

    ls_bit64 n = ast_child_count:p,id:blk;
    ls_bit64 i = 0;
    loop (; i < n ; i = i + 1 ;0;) {
        ls_bit64 stmt = ast_child:p,id:blk,i:i;
        ls_bit64 ks = get_ast_kind:p,id:stmt;
        or (ks == AST_VAR_DECL) {
            check_var_decl_local:s,p:p,stmt:stmt;
        };
        or (ks == AST_IF) {
            check_if_body:s,p:p,stmt:stmt,fn_ret_ts:fn_ret_ts;
        };
        or (ks == AST_FOR) {
            check_for_body:s,p:p,stmt:stmt,fn_ret_ts:fn_ret_ts;
        };
        or (ks == AST_BLOCK) {
            check_block:s,p:p,blk:stmt,fn_ret_ts:fn_ret_ts;
        };
        or (ks == AST_EXPR_STMT) {
            ls_bit64 e = get_ast_child1:p,id:stmt;
            or ((get_ast_kind:p,id:e) == AST_ASSIGN) {
                check_assign_s32:s,p:p,id:e;
            } or (1) {
                check_expr:s,p:p,id:e;
            };
        };
        or (ks == AST_RETURN) {
            check_return_s32:s,p:p,id:stmt,fn_ret_ts:fn_ret_ts;
        };
        or (ks == AST_RETURN_CONTRACT) {
            check_return_contract_s:s,p:p,node:stmt,fn_ret_ts:fn_ret_ts;
        };
        or (ks == AST_ASSIGN) {
            check_assign_s32:s,p:p,id:stmt;
        };
        or (ks == AST_OR_CHAIN) {
            s.in_or_chain = s.in_or_chain + 1;
            ls_bit64 n_or = ast_child_count:p,id:stmt;
            ls_bit64 jo = 0;
            loop (; jo < n_or ; ; ;) {
                ls_bit64 branch = ast_child:p,id:stmt,i:jo;
                ls_bit64 body2 = get_ast_child2:p,id:branch;

                // ★ 2026-12-16（对齐 C 版 check_or_chain）：or 链分支条件也要过一遍 check_expr
                //   （否则条件里的跨枚举运算 / 除零 不报）
                ls_bit64 cond2 = get_ast_child1:p,id:branch;
                or (cond2 != 0) { check_expr:s,p:p,id:cond2; };

                // ===== S5.2 临时检查：同一个 or 块内不能同时有 stop_or + loopStop / return =====
                or (body2 != 0) {
                    ls_bit64 nb = ast_child_count:p,id:body2;
                    ls_bit64 has_stop_or = 0;
                    ls_bit64 has_break   = 0;
                    ls_bit64 has_return  = 0;
                    ls_bit64 jb = 0;
                    loop (; jb < nb ; ; ;) {
                        ls_bit64 st2 = ast_child:p,id:body2,i:jb;
                        ls_bit64 k2 = get_ast_kind:p,id:st2;
                        or (k2 == AST_STOP_OR) { has_stop_or = 1; };
                        or (k2 == AST_BREAK)   { has_break   = 1; };
                        or (k2 == AST_RETURN)  { has_return  = 1; };
                        jb = jb + 1;
                    };

                    or (has_stop_or == 1 && has_break == 1) {
                        ls_bit64 _hv447 = as_lit:"orNext 和 loopStop 不能同时出现在同一个 or 块中";
                        ls_bit64_size msg_len = ls_strlen:_hv447;
                        ls_bit64 _hv13 = get_ast_line:p,id:branch;
                        ls_bit64 _hv14 = get_ast_col:p,id:branch;
                        ls_bit64 _hv153 = as_lit:"orNext 和 loopStop 不能同时出现在同一个 or 块中";
                        sema_add_error:s,line:_hv13,col:_hv14,msg_ptr:_hv153,msg_len:msg_len;
                    };
                    or (has_stop_or == 1 && has_return == 1) {
                        ls_bit64 _hv448 = as_lit:"orNext 和 return 不能同时出现在同一个 or 块中";
                        ls_bit64 msg_len2 = ls_strlen:_hv448;
                        ls_bit64 _hv15 = get_ast_line:p,id:branch;
                        ls_bit64 _hv16 = get_ast_col:p,id:branch;
                        ls_bit64 _hv154 = as_lit:"orNext 和 return 不能同时出现在同一个 or 块中";
                        sema_add_error:s,line:_hv15,col:_hv16,msg_ptr:_hv154,msg_len:msg_len2;
                    };
                };

                or (body2 != 0) { check_block:s,p:p,blk:body2,fn_ret_ts:fn_ret_ts; };
                jo = jo + 1;
            };

            s.in_or_chain = s.in_or_chain - 1;
        };
        or (ks == AST_STOP_OR) {
            or (s.in_or_chain == 0) {
                ls_bit64 _hv17 = get_ast_line:p,id:stmt;
                ls_bit64 _hv18 = get_ast_col:p,id:stmt;
                ls_bit64 _hv155 = as_lit:"orNext不跳出继续下一个or";
                ls_bit64 _hv449 = as_lit:"orNext不跳出继续下一个or";
                ls_bit64 _hv359 = ls_strlen:_hv449;
                sema_add_error:s,line:_hv17,col:_hv18,msg_ptr:_hv155,msg_len:_hv359;
            };
        };

    };

    return 0;
}

// ============================================================
// v2.0（2026-11-11）：规则 18 —— return 表达式必须包含
//   @OutputEnsures 声明的变量。与 C 侧 ls_outputEnsures_check_return 对齐。
//
// ★ 这是**无条件语义规则**，不受 --no-contract 影响：
//   用户写了 @OutputEnsures(ls_bit64 R)，就声明「返回对象是 R」。
//   return 不含 R → 契约没有可验证对象，阶段 2 的运行期守卫也无从展开。
//
// 用通用 ast_child 递归，不用按 kind 分支（连山有 ast_child/ast_child_count）。
// 返回 1 = 找到了，0 = 没找到
// ============================================================
ls_bit64 expr_contains_name:(Parser*)p,node:(ls_bit64)node,nptr:(ls_bit64)nptr,nlen:(ls_bit64)nlen{
    or (node == 0) { return 0; };
    or ((get_ast_kind:p,id:node) == AST_IDENT) {
        ls_bit64 iptr = get_ast_name_ptr:p,id:node;
        ls_bit64 ilen = get_ast_name_len:p,id:node;
        // str_eq:sp,len:len,lit:lit,lit_len:lit_len 是按长度逐字节比较，两个指针都行
        or (iptr != 0 && (str_eq:iptr,len:ilen,lit:nptr,lit_len:nlen) == 1) { return 1; };
    };
    ls_bit64 n = ast_child_count:p,id:node;
    ls_bit64 i = 0;
    loop (; i < n ; i = i + 1;) {
        ls_bit64 _hv411 = ast_child:p,id:node,i:i;
        or ((expr_contains_name:p,node:_hv411,nptr:nptr,nlen:nlen) == 1) { return 1; };
    };

    return 0;
}


// 规则 18 主检查：ret_expr 是否含 @OutputEnsures 声明形态的变量
// 返回 0 = 通过（或不需要检查），1 = 已报错
ls_bit64 contract_check_return_ident:(Sema*)s,p:(Parser*)p,ret_id:(ls_bit64)ret_id,ret_expr:(ls_bit64)ret_expr{
    or (ret_expr == 0) { return 0; };
    ls_bit64 fn = s.cur_func;
    or (fn == 0) { return 0; };

    ls_bit64 *fs[] = p.func_req_start;
    ls_bit64 *fc[] = p.func_req_count;
    ls_bit64 start = fs[fn];
    ls_bit64 cnt = fc[fn];
    or (cnt == 0) { return 0; };

    ls_bit64 *fpre[] = p.req_is_pre;
    ls_bit64 *ftf[]  = p.req_is_type_form;
    ls_bit64 *fnp[]  = p.req_name_ptr;
    ls_bit64 *fnl[]  = p.req_name_len;

    ls_bit64 n_decl = 0;
    ls_bit64 i = 0;
    loop (; i < cnt ; i = i + 1;) {
        ls_bit64 k = start + i;
        // 只看 @OutputEnsures（is_pre == 0）且类型声明形态
        or (fpre[k] == 0 && ftf[k] == 1 && fnp[k] != 0) {
            or ((expr_contains_name:p,node:ret_expr,nptr:fnp[k],nlen:fnl[k]) == 1) { return 0; };
            n_decl = n_decl + 1;
        };
    };


    // 有声明形态但 return 表达式一个都没引用 → 报错
    or (n_decl > 0) {
        ls_bit64 _hv19 = get_ast_line:p,id:ret_id;
        ls_bit64 _hv20 = get_ast_col:p,id:ret_id;
        ls_bit64 _hv156 = as_lit:"@OutputEnsures return 表达式必须包含 @OutputEnsures 声明的变量";
        sema_add_error:s,line:_hv19,col:_hv20,msg_ptr:_hv156,msg_len:74;
        return 1;
    };
    return 0;
}


ls_bit64 check_return_s32:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id,fn_ret_ts:(TypeStr*)fn_ret_ts{
    ls_bit64 expr_id = get_ast_child1:p,id:id;

    // v2.0（2026-11-11）：规则 18 —— return 必须含 @OutputEnsures 声明变量
    //   ★ 无条件执行，不受 check_contract / strict 影响（与 C 侧一致）
    contract_check_return_ident:s,p:p,ret_id:id,ret_expr:expr_id;

    // S4: 返回类型匹配
    or (fn_ret_ts != 0) {
        ls_bit64 _hv157 = as_lit:"void";
                                    ls_bit64 _hv158 = as_lit:"ls_void";
        ls_bit64 is_void = ((str_eq:(fn_ret_ts.ptr),len:(fn_ret_ts.len),lit:_hv157,lit_len:4) == 1 ||
                            (str_eq:(fn_ret_ts.ptr),len:(fn_ret_ts.len),lit:_hv158,lit_len:7) == 1);
        or (is_void == 1) {
            or (expr_id != 0) {
                ls_bit64 _hv21 = get_ast_line:p,id:id;
                ls_bit64 _hv22 = get_ast_col:p,id:id;
                ls_bit64 _hv159 = as_lit:"void 函数不能 return 值";
                sema_add_error:s,line:_hv21,col:_hv22,msg_ptr:_hv159,msg_len:28;
            };
            return 0;
        };
        or (expr_id == 0) {
            ls_bit64 _hv23 = get_ast_line:p,id:id;
            ls_bit64 _hv24 = get_ast_col:p,id:id;
            ls_bit64 _hv160 = as_lit:"非 void 函数必须 return 值";
            sema_add_error:s,line:_hv23,col:_hv24,msg_ptr:_hv160,msg_len:32;
            return 0;
        };
        TypeStr *et = check_expr:s,p:p,id:expr_id;



        ls_bit64 etv = et;
        or (etv != 0 && (type_compat:et,b:fn_ret_ts) != 1) {
            // return 类型不匹配
            ls_bit64 _hv25 = get_ast_line:p,id:id;
            ls_bit64 _hv26 = get_ast_col:p,id:id;
            ls_bit64 _hv161 = as_lit:"return type mismatch";
            sema_add_error:s,line:_hv25,col:_hv26,msg_ptr:_hv161,msg_len:20;
        };
    };

    ls_bit64 has_ret_ts = 1;
    or (fn_ret_ts == 0) { has_ret_ts = 0; };
    or (has_ret_ts == 0 && expr_id != 0) {
        check_expr:s,p:p,id:expr_id;
    };
    return 0;
}



// ============================================================
// v3.1 三种契约：返回契约 / 变量契约（对齐 C 侧 sema.c）
// ============================================================

// 谓词里是否残留未解析的契约节点
ls_bit64 pred_has_at:(Parser*)p,n:(ls_bit64)n{
    or (n == 0) { return 0; };
    ls_bit64 k = get_ast_kind:p,id:n;
    or (k == AST_CALL_CONTRACT) { return 1; };
    or (k == AST_RETURN_CONTRACT) { return 1; };
    or (k == AST_VAR_CONTRACT) { return 1; };

    ls_bit64 _hv412 = get_ast_child1:p,id:n;
    or (k == AST_UNARY) { return pred_has_at:p,n:_hv412; };
    ls_bit64 _hv413 = get_ast_child1:p,id:n;
    or (k == AST_ADDR)  { return pred_has_at:p,n:_hv413; };
    ls_bit64 _hv414 = get_ast_child1:p,id:n;
    or (k == AST_DEREF) { return pred_has_at:p,n:_hv414; };
    ls_bit64 _hv415 = get_ast_child1:p,id:n;
    or (k == AST_CAST)  { return pred_has_at:p,n:_hv415; };
    or (k == AST_BINARY) {
        ls_bit64 _hv416 = get_ast_child1:p,id:n;
        or ((pred_has_at:p,n:_hv416) == 1) { return 1; };
        ls_bit64 _hv95 = get_ast_child2:p,id:n;
        return pred_has_at:p,n:_hv95;
    };
    or (k == AST_CALL) {
        ls_bit64 nc = ast_child_count:p,id:n;
        ls_bit64 ic = 1;
        loop (; ic < nc ; ic = ic + 1 ;0;) {
            ls_bit64 _hv417 = ast_child:p,id:n,i:ic;
            or ((pred_has_at:p,n:_hv417) == 1) { return 1; };
        };

        return 0;
    };
    return 0;
}


// AST 是否引用了指定名字
ls_bit64 ast_refs_ident:(Parser*)p,n:(ls_bit64)n,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len{
    or (n == 0) { return 0; };
    ls_bit64 k = get_ast_kind:p,id:n;
    or (k == AST_IDENT) {
        ls_bit64 np = get_ast_name_ptr:p,id:n;
        ls_bit64 nl = get_ast_name_len:p,id:n;
        or (nl == name_len && (str_eq:np,len:nl,lit:name_ptr,lit_len:name_len) == 1) { return 1; };
        return 0;
    };
    ls_bit64 _hv418 = get_ast_child1:p,id:n;
    or (k == AST_UNARY) { return ast_refs_ident:p,n:_hv418,name_ptr:name_ptr,name_len:name_len; };
    ls_bit64 _hv419 = get_ast_child1:p,id:n;
    or (k == AST_ADDR)  { return ast_refs_ident:p,n:_hv419,name_ptr:name_ptr,name_len:name_len; };
    ls_bit64 _hv420 = get_ast_child1:p,id:n;
    or (k == AST_DEREF) { return ast_refs_ident:p,n:_hv420,name_ptr:name_ptr,name_len:name_len; };
    ls_bit64 _hv421 = get_ast_child1:p,id:n;
    or (k == AST_CAST)  { return ast_refs_ident:p,n:_hv421,name_ptr:name_ptr,name_len:name_len; };
    or (k == AST_BINARY) {
        ls_bit64 _hv422 = get_ast_child1:p,id:n;
        or ((ast_refs_ident:p,n:_hv422,name_ptr:name_ptr,name_len:name_len) == 1) { return 1; };
        ls_bit64 _hv102 = get_ast_child2:p,id:n;
        return ast_refs_ident:p,n:_hv102,name_ptr:name_ptr,name_len:name_len;
    };
    or (k == AST_ARRAY_SUBSCRIPT) {
        ls_bit64 _hv423 = get_ast_child1:p,id:n;
        or ((ast_refs_ident:p,n:_hv423,name_ptr:name_ptr,name_len:name_len) == 1) { return 1; };
        ls_bit64 _hv104 = get_ast_child2:p,id:n;
        return ast_refs_ident:p,n:_hv104,name_ptr:name_ptr,name_len:name_len;
    };
    or (k == AST_MEMBER_ACCESS) {
        ls_bit64 _hv105 = get_ast_child1:p,id:n;
        return ast_refs_ident:p,n:_hv105,name_ptr:name_ptr,name_len:name_len;
    };
    or (k == AST_CALL) {
        ls_bit64 nc = ast_child_count:p,id:n;
        ls_bit64 ic = 0;
        loop (; ic < nc ; ic = ic + 1 ;0;) {
            ls_bit64 _hv424 = ast_child:p,id:n,i:ic;
            or ((ast_refs_ident:p,n:_hv424,name_ptr:name_ptr,name_len:name_len) == 1) { return 1; };
        };

        return 0;
    };
    return 0;
}


// AST 里是否含「init 中出现过的标识符」
ls_bit64 ast_has_ident_in:(Parser*)p,n:(ls_bit64)n,init:(ls_bit64)init{
    or (n == 0) { return 0; };
    ls_bit64 k = get_ast_kind:p,id:n;
    or (k == AST_IDENT) {
        ls_bit64 np = get_ast_name_ptr:p,id:n;
        ls_bit64 nl = get_ast_name_len:p,id:n;
        or (init == 0) { return 1; };
        return ast_refs_ident:p,n:init,name_ptr:np,name_len:nl;
    }
    or (k == AST_UNARY) {ls_bit64 _hv425 = get_ast_child1:p,id:n; return ast_has_ident_in:p,n:_hv425,init:init; }
    or (k == AST_ADDR)  {ls_bit64 _hv426 = get_ast_child1:p,id:n; return ast_has_ident_in:p,n:_hv426,init:init; }
    or (k == AST_DEREF) {ls_bit64 _hv427 = get_ast_child1:p,id:n; return ast_has_ident_in:p,n:_hv427,init:init; }
    or (k == AST_CAST)  {ls_bit64 _hv428 = get_ast_child1:p,id:n; return ast_has_ident_in:p,n:_hv428,init:init; }
    or (k == AST_BINARY) {
        ls_bit64 _hv429 = get_ast_child1:p,id:n;
        or ((ast_has_ident_in:p,n:_hv429,init:init) == 1) { return 1; };
        ls_bit64 _hv112 = get_ast_child2:p,id:n;
        return ast_has_ident_in:p,n:_hv112,init:init;
    }
    or (k == AST_ARRAY_SUBSCRIPT) {
        ls_bit64 _hv430 = get_ast_child1:p,id:n;
        or ((ast_has_ident_in:p,n:_hv430,init:init) == 1) { return 1; };
        ls_bit64 _hv114 = get_ast_child2:p,id:n;
        return ast_has_ident_in:p,n:_hv114,init:init;
    }
    or (k == AST_MEMBER_ACCESS) {
        ls_bit64 _hv115 = get_ast_child1:p,id:n;
        return ast_has_ident_in:p,n:_hv115,init:init;
    }
    or (k == AST_CALL) {
        ls_bit64 nc = ast_child_count:p,id:n;
        ls_bit64 ic = 0;
        loop (; ic < nc ; ic = ic + 1 ;0;) {
            ls_bit64 _hv431 = ast_child:p,id:n,i:ic;
            or ((ast_has_ident_in:p,n:_hv431,init:init) == 1) { return 1; };
        };

        return 0;
    }
    or (1){return 0;};
}


// 谓词形态校验：只允许「单一比较」或「布尔返回函数调用」
//   what_ptr/what_len = "返回契约" / "变量契约"
ls_bit64 check_pred_form:(Parser*)p,s:(Sema*)s,cond:(ls_bit64)cond,what_ptr:(ls_bit64)what_ptr,what_len:(ls_bit64)what_len{
    or (cond == 0) { return 0; };

    or ((pred_has_at:p,n:cond) == 1) {
        ls_bit64 _hv27 = get_ast_line:p,id:cond;
        ls_bit64 _hv28 = get_ast_col:p,id:cond;
        ls_bit64 _hv162 = as_lit:"谓词内不能出现 @";
        sema_add_error:s,line:_hv27,col:_hv28,msg_ptr:_hv162,msg_len:23;
        return 0;
    };

    // A：单一比较
    ls_bit64 k = get_ast_kind:p,id:cond;
    or (k == AST_BINARY) {
        ls_bit64 op = get_ast_op:p,id:cond;
        or (op == AST_OP_EQ) { return 1; }
        or (op == AST_OP_NE) { return 1; }
        or (op == AST_OP_LT) { return 1; }
        or (op == AST_OP_GT) { return 1; }
        or (op == AST_OP_LE) { return 1; }
        or (op == AST_OP_GE) { return 1; };
    };

    // B：布尔返回函数调用
    or (k == AST_CALL) {
        ls_bit64 callee = get_ast_child1:p,id:cond;
        or ((get_ast_kind:p,id:callee) == AST_IDENT) { return 1; };
    };

    ls_bit64 _hv29 = get_ast_line:p,id:cond;
    ls_bit64 _hv30 = get_ast_col:p,id:cond;
    ls_bit64 _hv163 = as_lit:"谓词的形态不合法：只允许单一比较或布尔返回函数调用";
    sema_add_error:s,line:_hv29,col:_hv30,msg_ptr:_hv163,msg_len:75;
    return 0;
}


// 返回契约 return @(P);
ls_bit64 check_return_contract_s:(Sema*)s,p:(Parser*)p,node:(ls_bit64)node,fn_ret_ts:(TypeStr*)fn_ret_ts{
    or (node == 0) { return 0; };
    or ((get_ast_kind:p,id:node) != AST_RETURN_CONTRACT) { return 0; };

    // ls_void 函数禁止
    or (fn_ret_ts != 0) {
        ls_bit64 tp = fn_ret_ts[0];
        ls_bit64 tl = fn_ret_ts[1];
        ls_bit64 _hv164 = as_lit:"void";
        ls_bit64 _hv165 = as_lit:"ls_void";
        or ((str_eq:tp,len:tl,lit:_hv164,lit_len:4) == 1 || (str_eq:tp,len:tl,lit:_hv165,lit_len:7) == 1) {
            ls_bit64 _hv31 = get_ast_line:p,id:node;
            ls_bit64 _hv32 = get_ast_col:p,id:node;
            ls_bit64 _hv166 = as_lit:"ls_void 函数不能用返回契约";
            sema_add_error:s,line:_hv31,col:_hv32,msg_ptr:_hv166,msg_len:35;
            return 0;
        };
    };

    ls_bit64 cond = get_ast_child1:p,id:node;
    or (cond == 0) {
        ls_bit64 _hv33 = get_ast_line:p,id:node;
        ls_bit64 _hv34 = get_ast_col:p,id:node;
        ls_bit64 _hv167 = as_lit:"返回契约缺少谓词";
        sema_add_error:s,line:_hv33,col:_hv34,msg_ptr:_hv167,msg_len:24;
        return 0;
    };

    ls_bit64 _hv168 = as_lit:"返回契约";
    or ((check_pred_form:p,s:s,cond:cond,what_ptr:_hv168,what_len:12) == 0) { return 0; };
    check_expr:s,p:p,id:cond;

    // 编译期折叠：假 → 报错（空 EvalCtx：无参数常量）
    EvalCtx *ectx = ls_alloc:40;
    ectx.param_names = 0;
    ectx.param_name_lens = 0;
    ectx.param_const_vals = 0;
    ectx.n_params = 0;
    ls_bit64 v = 0;
    or ((eval_const_expr:s,p:p,id:cond,ctx:ectx,out_val:(&v)) == 1) {
        or (v == 0) {
            ls_bit64 _hv35 = get_ast_line:p,id:node;
            ls_bit64 _hv36 = get_ast_col:p,id:node;
            ls_bit64 _hv169 = as_lit:"返回契约违反：条件在编译期求值为假";
            sema_add_error:s,line:_hv35,col:_hv36,msg_ptr:_hv169,msg_len:51;
        };
    };
    return 0;
}


// 变量契约 T x = @(P)(E);
ls_bit64 check_var_contract_s:(Sema*)s,p:(Parser*)p,node:(ls_bit64)node,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len{
    or (node == 0) { return 0; };
    or ((get_ast_kind:p,id:node) != AST_VAR_CONTRACT) { return 0; };

    ls_bit64 cond = get_ast_child1:p,id:node;
    ls_bit64 init = get_ast_child2:p,id:node;

    or (cond == 0) {
        ls_bit64 _hv37 = get_ast_line:p,id:node;
        ls_bit64 _hv38 = get_ast_col:p,id:node;
        ls_bit64 _hv170 = as_lit:"变量契约缺少谓词";
        sema_add_error:s,line:_hv37,col:_hv38,msg_ptr:_hv170,msg_len:24;
        return 0;
    };

    ls_bit64 _hv171 = as_lit:"变量契约";
    or ((check_pred_form:p,s:s,cond:cond,what_ptr:_hv171,what_len:12) == 0) { return 0; };

    // 引用约束
    or (init == 0) {
        or ((ast_refs_ident:p,n:cond,name_ptr:name_ptr,name_len:name_len) == 0) {
            ls_bit64 _hv39 = get_ast_line:p,id:node;
            ls_bit64 _hv40 = get_ast_col:p,id:node;
            ls_bit64 _hv172 = as_lit:"变量契约的谓词必须引用被声明变量";
            sema_add_error:s,line:_hv39,col:_hv40,msg_ptr:_hv172,msg_len:48;
            return 0;
        };
    };
    or (init != 0) {
        or ((ast_refs_ident:p,n:cond,name_ptr:name_ptr,name_len:name_len) == 0) {
            or ((ast_has_ident_in:p,n:cond,init:init) == 0) {
                ls_bit64 _hv41 = get_ast_line:p,id:node;
                ls_bit64 _hv42 = get_ast_col:p,id:node;
                ls_bit64 _hv173 = as_lit:"变量契约的谓词必须引用初始值里出现的变量";
                sema_add_error:s,line:_hv41,col:_hv42,msg_ptr:_hv173,msg_len:60;
                return 0;
            };
        };
    };

    check_expr:s,p:p,id:cond;
    or (init != 0) { check_expr:s,p:p,id:init; };
    return 0;
}


// ★ 2026-12-16（对齐 C 版 FlexBind）：柔性数组绑定表
ls_bit64 flex_find:(Sema*)s,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len{
    ls_bit64 fi = 0;
    loop (; fi < s.flex_n ; fi = fi + 1 ;0;) {
        ls_bit64 *fnp[] = s.flex_name_ptr;
        ls_bit64 *fnl[] = s.flex_name_len;
        or (fnl[fi] == name_len && (str_eq:fnp[fi],len:name_len,lit:name_ptr,lit_len:name_len) == 1) { return fi; };
    };
    return 0 - 1;
}

ls_bit64 flex_add:(Sema*)s,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,is_bound:(ls_bit64)is_bound{
    ls_bit64 e = flex_find:s,name_ptr:name_ptr,name_len:name_len;
    or (e != 0 - 1) { return e; };
    or (s.flex_n >= 512) { return 0 - 1; };
    ls_bit64 *fnp[] = s.flex_name_ptr;
    ls_bit64 *fnl[] = s.flex_name_len;
    ls_bit64 *fib[] = s.flex_is_bound;
    fnp[s.flex_n] = name_ptr;
    fnl[s.flex_n] = name_len;
    fib[s.flex_n] = is_bound;
    s.flex_n = s.flex_n + 1;
    return s.flex_n - 1;
}

ls_bit64 flex_set_bound:(Sema*)s,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,is_bound:(ls_bit64)is_bound{
    ls_bit64 e = flex_find:s,name_ptr:name_ptr,name_len:name_len;
    or (e == 0 - 1) { return 0 - 1; };
    ls_bit64 *fib[] = s.flex_is_bound;
    fib[e] = is_bound;
    return e;
}

ls_bit64 check_var_decl_local:(Sema*)s,p:(Parser*)p,stmt:(ls_bit64)stmt{
    ls_bit64 name_ptr = get_ast_name_ptr:p,id:stmt;
    ls_bit64_size name_len = get_ast_name_len:p,id:stmt;
    ls_bit64 vtype = get_ast_child1:p,id:stmt;
    ls_bit64 init = get_ast_child2:p,id:stmt;
    // ★ 2026-12-16：柔性数组（T a[];）登记到绑定表；有初始化表达式视为已绑定
    or (vtype != 0 && (ast_get_array_size:p,id:vtype) == 0 - 1) {
        ls_bit64 flex_init_binds = 0;
        or (init != 0) { flex_init_binds = 1; };
        ls_bit64 fe0 = flex_add:s,name_ptr:name_ptr,name_len:name_len,is_bound:flex_init_binds;
    };
    ls_bit64 const_val = 0;
    ls_bit64 has_const = 0;
    or (init != 0) {
        or ((get_ast_kind:p,id:init) == AST_INT_LIT) {
            const_val = get_ast_int:p,id:init;
            has_const = 1;
        };
    };

    // v3.1：变量契约 T x = @(P)(E);
    or (init != 0 && (get_ast_kind:p,id:init) == AST_VAR_CONTRACT) {
        check_var_contract_s:s,p:p,node:init,name_ptr:name_ptr,name_len:name_len;
        ls_bit64 flags2 = get_ast_flags:p,id:stmt;
        ls_bit64 is_const2 = flags2 & AST_FLAG_VAR_IS_CONST;
        ls_bit64 kind2 = SYM_VAR;
        or (is_const2 == 1) { kind2 = SYM_CONST; };
        symtab_insert:s.st,kind:kind2,name_ptr:name_ptr,name_len:name_len,node:stmt,type_node:vtype,const_val:0,has_const:0;
        return 0;
    };

    // S4: 初始化类型匹配
    or (init != 0) {
        TypeStr *vt = type_from_ast:p,st:s.st,type_node:vtype;
        TypeStr *it = check_expr:s,p:p,id:init;
        ls_bit64 vtv = vt;
        ls_bit64 itv = it;
        ls_bit64 tcres = 0;
        or (vtv != 0 && itv != 0) { tcres = type_compat:vt,b:it; };
        // ★ 2026-12-16（对齐 C 版 check_mem_hat_init / check_ptr_hat_init）：
        //   指针 ← 值   → 「不能对指针进行数据类型赋值」
        //   指针 ← 指针 → 「指针禁止同级复制」
        ls_bit64 phat_reported = 0;
        ls_bit64 _pl = get_ast_line:p,id:init;
        ls_bit64 _pc = get_ast_col:p,id:init;
        // ls_mem / void 家族（通用指针）不戴帽子：与任意指针互转放行
        ls_bit64 _pgeneric = 0;
        or (vtv != 0) {
            ls_bit64 _vnp = vt.ptr;
            ls_bit64 _vnl = vt.len;
            ls_bit64 _l1 = as_lit:"ls_mem";
            or (_vnp != 0 && _vnl >= 6 && (str_eq:_vnp,len:_vnl,lit:_l1,lit_len:6) == 1) { _pgeneric = 1; };
        };
        or (itv != 0) {
            ls_bit64 _inp = it.ptr;
            ls_bit64 _inl = it.len;
            ls_bit64 _l2 = as_lit:"ls_mem";
            or (_inp != 0 && _inl >= 6 && (str_eq:_inp,len:_inl,lit:_l2,lit_len:6) == 1) { _pgeneric = 1; };
        };
        // ★ 2026-12-16 15:50 对齐 C 版 sema.c:3260：声明类型是数组（含 `T *b[] = buf;` 别名写法）
        //   时不做指针铁律检查（vt.depth 在数组上也会>0 而误报）。
        ls_bit64 _is_arr_decl = 0;
        or (vtype != 0) {
            ls_bit64 _ad1 = ast_get_array_size:p,id:vtype;
            ls_bit64 _ad2 = ast_get_n_dims:p,id:vtype;
            or (_ad1 > 0 || _ad2 > 0) { _is_arr_decl = 1; };
        };
        or (vtv != 0 && vt.depth > 0 && _pgeneric == 0 && _is_arr_decl == 0) {
            ls_bit64 _iokind = get_ast_kind:p,id:init;
            ls_bit64 _ip_is_ident = 0;
            or (_iokind == AST_IDENT) { _ip_is_ident = 1; };
            or (itv != 0 && it.depth > 0 && _ip_is_ident == 1) {
                // 指针 ← 裸指针变量 → 同级复制
                ls_bit64 _pm1 = as_lit:"指针禁止同级复制（禁止同一个地址出现两个指针）";
                sema_add_error:s,line:_pl,col:_pc,msg_ptr:_pm1,msg_len:69;
                phat_reported = 1;
            };
            // 指针 ← 非指针值（整型变量 / 整数字面量 / 非地址表达式）
            or (1) {
                ls_bit64 _ip_is_ok = 0;
                or (_iokind == AST_ADDR) { _ip_is_ok = 1; };
                or (_iokind == AST_CAST) { _ip_is_ok = 1; };
                or (_iokind == AST_STRING_LIT) { _ip_is_ok = 1; };
                or (_iokind == AST_CALL) { _ip_is_ok = 1; };
                or (_iokind == AST_BINARY) { _ip_is_ok = 1; };
                or (_iokind == AST_INT_LIT) { _ip_is_ok = 1; };  // 0 / NULL
                // ★ 2026-12-16 15:45 对齐 C 版 check_ptr_hat_init：
                //   数组下标 / 成员访问 / 解引用 也放行（自举源码大量 `Parser *pp = ps_2[i];`）
                or (_iokind == AST_ARRAY_SUBSCRIPT) { _ip_is_ok = 1; };
                or (_iokind == AST_MEMBER_ACCESS) { _ip_is_ok = 1; };
                or (_iokind == AST_DEREF) { _ip_is_ok = 1; };
                or (itv != 0 && it.depth > 0) { _ip_is_ok = 1; };
                or (_ip_is_ok == 0) {
                    ls_bit64 _pm2 = as_lit:"不能对指针进行数据类型赋值（正确写法：T *p = &x;）";
                    sema_add_error:s,line:_pl,col:_pc,msg_ptr:_pm2,msg_len:66;
                    phat_reported = 1;
                };
            };
        };
        or (vtv != 0 && itv != 0 && tcres != 1 && phat_reported == 0) {
            ls_bit64 _hv43 = get_ast_line:p,id:stmt;
            ls_bit64 _hv44 = get_ast_col:p,id:stmt;
            ls_bit64 _hv174 = as_lit:"初始化类型不匹配";
            sema_add_error:s,line:_hv43,col:_hv44,msg_ptr:_hv174,msg_len:24;
        };
    };

    ls_bit64 flags = get_ast_flags:p,id:stmt;
    ls_bit64 is_const = flags & AST_FLAG_VAR_IS_CONST;    /* bit 0 = is_const（VAR_DECL 的 flags） */
    ls_bit64 kind = SYM_VAR;
    or (is_const == 1) { kind = SYM_CONST; };

    // ★ 2026-12-04（对齐 C 版）：插入前做函数体命名唯一性检查。
    //   规则：整个函数体共用一个作用域，形参/局部/常量无论多少层都不许重名，
    //   也不许与全局同名（连山不做遮蔽）。
    //   ⚠️ 连山限制：or 块不能嵌套 → 全用状态变量 + 单层 or。

    // 1) 与全局同名？
    SymTab *stv = s.st;
    ls_bit64_symbol ghit = symtab_lookup_global:stv,name_ptr:name_ptr,name_len:name_len;
    ls_bit64 gdot = 0;
    or (ghit < stv.n_syms) {
        ls_bit64 gsn[] = stv.sym_node;
        or (gsn[ghit] != stmt) { gdot = 1; };
    };
    or (gdot == 1) {
        ls_bit64 _hv45 = get_ast_line:p,id:stmt;
        ls_bit64 _hv46 = get_ast_col:p,id:stmt;
        ls_bit64 _hv175 = as_lit:"全局、局部变量名有重名";
        sema_add_error:s,line:_hv45,col:_hv46,msg_ptr:_hv175,msg_len:33;
    };

    // 2) 与函数体内已有的名字重名？（形参 / 局部 / 常量）
    ls_bit64_symbol fhit = symtab_lookup_in_func_body:stv,s:s,name_ptr:name_ptr,name_len:name_len,skip_node:stmt;
    ls_bit64 fdot = 0;
    ls_bit64 fkind = 0;
    or (fhit < stv.n_syms) {
        ls_bit64 fsn[] = stv.sym_node;
        ls_bit64 fk[] = stv.sym_kind;
        or (fsn[fhit] != stmt) { fdot = 1; fkind = fk[fhit]; };
    };

    // 是否数组（看声明类型 AST）
    ls_bit64 is_arr = 0;
    ls_bit64 vtype_is_type = 0;
    or (vtype != 0) {
        or ((get_ast_kind:p,id:vtype) == AST_TYPE) { vtype_is_type = 1; };
    };
    or (vtype_is_type == 1) {
        ls_bit64 ands[] = p.ast_n_dims;
        ls_bit64 asz[] = p.ast_array_size;
        or (ands[vtype] > 0) { is_arr = 1; };
        or (asz[vtype] != 0) { is_arr = 1; };
    };

    or (fdot == 1) {
        or (fkind == SYM_PARAM) {
            ls_bit64 _hv176 = as_lit:"局部变量 '";
            ls_bit64 _hv177 = as_lit:"' 与形参名字相同（无论在那一层，必须保障命名的唯一性）";
            ErrMsg *em1 = make_err_msg:p,prefix_ptr:_hv176,prefix_len:14,name_ptr:name_ptr,name_len:name_len,suffix_ptr:_hv177,suffix_len:80;
            ls_bit64 em1p = em1.ptr;
            ls_bit64 em1l = em1.len;
            ls_bit64 _hv47 = get_ast_line:p,id:stmt;
            ls_bit64 _hv48 = get_ast_col:p,id:stmt;
            sema_add_error:s,line:_hv47,col:_hv48,msg_ptr:em1p,msg_len:em1l;
        }
        or (fkind != SYM_PARAM && is_arr == 1) {
            ls_bit64 _hv49 = get_ast_line:p,id:stmt;
            ls_bit64 _hv50 = get_ast_col:p,id:stmt;
            ls_bit64 _hv178 = as_lit:"数组名重名";
            sema_add_error:s,line:_hv49,col:_hv50,msg_ptr:_hv178,msg_len:15;
        }
        or (fkind != SYM_PARAM && is_arr == 0) {
            ls_bit64 _hv179 = as_lit:"函数体内有重名 '";
            ls_bit64 _hv180 = as_lit:"'（无论在那一层，必须保障命名的唯一性）";
            ErrMsg *em2 = make_err_msg:p,prefix_ptr:_hv179,prefix_len:23,name_ptr:name_ptr,name_len:name_len,suffix_ptr:_hv180,suffix_len:58;
            ls_bit64 em2p = em2.ptr;
            ls_bit64 em2l = em2.len;
            ls_bit64 _hv51 = get_ast_line:p,id:stmt;
            ls_bit64 _hv52 = get_ast_col:p,id:stmt;
            sema_add_error:s,line:_hv51,col:_hv52,msg_ptr:em2p,msg_len:em2l;
        };
    };

    symtab_insert:stv,kind:kind,name_ptr:name_ptr,name_len:name_len,node:stmt,type_node:vtype,const_val:const_val,has_const:has_const;
    return 0;
}



ls_bit64 check_if_body:(Sema*)s,p:(Parser*)p,stmt:(ls_bit64)stmt,fn_ret_ts:(TypeStr*)fn_ret_ts{
    // ★ 2026-12-16（对齐 C 版）：`or (cond) {}` 在自举版 AST 里是 AST_IF，
    //   cond 也要过一遍 check_expr（跨枚举运算 / 除零 等 check_binary_t 里的报错）
    ls_bit64 cond2 = get_ast_child1:p,id:stmt;
    or (cond2 != 0) { check_expr:s,p:p,id:cond2; };
    ls_bit64 then_blk = get_ast_child2:p,id:stmt;
    or (then_blk != 0) { check_block:s,p:p,blk:then_blk,fn_ret_ts:fn_ret_ts; };
    ls_bit64 else_blk = get_ast_child3:p,id:stmt;
    or (else_blk != 0) { check_block:s,p:p,blk:else_blk,fn_ret_ts:fn_ret_ts; };
    return 0;
}


ls_bit64 check_for_body:(Sema*)s,p:(Parser*)p,stmt:(ls_bit64)stmt,fn_ret_ts:(TypeStr*)fn_ret_ts{
    // ★ 2026-12-04（对齐 C 版 check_for）：loop 也不再新开作用域。
    //   整个函数体一个作用域，循环变量 i 与其它名字同样必须唯一。

    ls_bit64 init = get_ast_child1:p,id:stmt;
    or (init != 0) {
        or ((get_ast_kind:p,id:init) == AST_VAR_DECL) {
            check_var_decl_local:s,p:p,stmt:init;
        };
    };

    ls_bit64 body = get_ast_child4:p,id:stmt;
    or (body != 0) { check_block:s,p:p,blk:body,fn_ret_ts:fn_ret_ts; };

    return 0;
}



open ls_bit64 check_var_decl_s1:(Parser*)p,st:(SymTab*)st,d:(ls_bit64)d{
    ls_bit64 name_ptr = get_ast_name_ptr:p,id:d;
    ls_bit64_size name_len = get_ast_name_len:p,id:d;
    ls_bit64 init = get_ast_child2:p,id:d;
    ls_bit64 const_val = 0;
    ls_bit64 has_const = 0;
    or (init != 0) {
        or ((get_ast_kind:p,id:init) == AST_INT_LIT) {
            const_val = get_ast_int:p,id:init;
            has_const = 1;
        };
    };
    /* v2.0 修：原来一律插 SYM_CONST（S1 临时实现），导致普通变量也被判
     *   「不可赋值」。按 flags 的 bit0（AST_FLAG_VAR_IS_CONST）区分。 */
    ls_bit64 flags = get_ast_flags:p,id:d;
    ls_bit64 kind = SYM_VAR;
    or ((flags & AST_FLAG_VAR_IS_CONST) != 0) { kind = SYM_CONST; };
    /* v2.0 修：type_node 必须传 child1（AST_TYPE 节点），
     *   否则 check_member_t 拿不到变量类型 → 全部误报
     *   "member access on non-struct"。 */
    ls_bit64 vtype = get_ast_child1:p,id:d;
    symtab_insert:st,kind:kind,name_ptr:name_ptr,name_len:name_len,node:d,type_node:vtype,const_val:const_val,has_const:has_const;
    /* ★ 2026-12-18（对齐 C 版 / 321·322）：全局变量也要登记定义模块 + 可见性。
     *   symtab_insert 默认 module=0/vis=1（老约定，工作区全局变量都当主模块的）。
     *   这里按 flags 里是否带 open 标：open → vis=1，非 open → vis=0（仅本模块内可见），
     *   module 一律记 st.cur_module（可能被调用时 st.mod_cur 为 -1 → 用 0 兜底）。 */
    ls_bit64_symbol vfi = symtab_lookup_global:st,name_ptr:name_ptr,name_len:name_len;
    or (vfi < st.n_syms) {
        ls_bit64 v_flags = get_ast_flags:p,id:d;
        ls_bit64 v_open = (v_flags & AST_FLAG_VAR_IS_OPEN) / AST_FLAG_VAR_IS_OPEN;
        ls_bit64 svsv[] = st.sym_vis;
        ls_bit64 smdv[] = st.sym_module;
        svsv[vfi] = v_open;
        smdv[vfi] = st.cur_module;
    };
    return 0;
}


// ============================================================
// S3.1: 表达式检查（只做 AST_IDENT）
// 返回 0 表示类型未知（S3.1 不推类型）
// ============================================================
ls_bit64 check_expr_s31:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id{
    or (id == 0) { return 0; };
    ls_bit64 k = get_ast_kind:p,id:id;

    or (k == AST_IDENT) {
        ls_bit64 name_ptr = get_ast_name_ptr:p,id:id;
        ls_bit64_size name_len = get_ast_name_len:p,id:id;
        ls_bit64 line = get_ast_line:p,id:id;
        ls_bit64 col = get_ast_col:p,id:id;

        // 内置常量
        ls_bit64 _hv181 = as_lit:"LS_TRUE";
        ls_bit64 _hv182 = as_lit:"LS_FALSE";
        ls_bit64 _hv183 = as_lit:"LS_UNKNOWN";
        or ((str_eq:name_ptr,len:name_len,lit:_hv181,lit_len:7) == 1 ||
            (str_eq:name_ptr,len:name_len,lit:_hv182,lit_len:8) == 1 ||
            (str_eq:name_ptr,len:name_len,lit:_hv183,lit_len:10) == 1) {
            return 0;
        };

        // 查符号
       SymTab *tab = s.st;
        ls_bit64_symbol j = symtab_lookup:tab,name_ptr:name_ptr,name_len:name_len;
        or (j >= tab.n_syms)  {
            // 报错：check_ident 未定义 'x'
            ls_bit64 _hv184 = as_lit:"未定义的标识符 '";
            ls_bit64 _hv185 = as_lit:"'";
            ErrMsg *msg = make_err_msg:p,prefix_ptr:_hv184,prefix_len:23,name_ptr:name_ptr,name_len:name_len,suffix_ptr:_hv185,suffix_len:1;
            sema_add_error:s,line:line,col:col,msg_ptr:msg.ptr,msg_len:msg.len;
            return 0;
        };
        // ★ 2026-12-18（对齐 C 版 check_ident / 321·322）：
        //   找到了符号（非 open 的跨模块变量），但 vis==0 且 module!=-1（全局）且 !=cur_module
        //   → 视同未定义。注意：局部变量 sym_module 恒为 -1，不参与判定。
        ls_bit64 _skv[] = tab.sym_kind;
        ls_bit64 _smv[] = tab.sym_module;
        ls_bit64 _svv[] = tab.sym_vis;
        or ((_skv[j] == SYM_VAR || _skv[j] == SYM_CONST) && _svv[j] == 0 && _smv[j] != 0 - 1 && _smv[j] != tab.cur_module) {
            ls_bit64 _hv186 = as_lit:"未定义的标识符 '";
            ls_bit64 _hv187 = as_lit:"'";
            ErrMsg *msg2 = make_err_msg:p,prefix_ptr:_hv186,prefix_len:23,name_ptr:name_ptr,name_len:name_len,suffix_ptr:_hv187,suffix_len:1;
            sema_add_error:s,line:line,col:col,msg_ptr:msg2.ptr,msg_len:msg2.len;
            return 0;
        };
        return 0;
    };

    // S3.1 其他表达式全跳过
    return 0;
}


// ============================================================
// S3.2: check_expr（递归推类型）
// ============================================================
// ============================================================
// ★ 2026-12-16（对齐 C 版 fold_const_int）：除零/溢除的编译期常量折叠判定
//   只认：整数字面量 / 枚举成员（SYM_CONST+const_val）/ 强转（剥掉再折）/ 一元 / 二元算术
//   普通变量（SYM_VAR / SYM_PARAM）→ 折不出来 = 运行期值 → 不报错
//   返回 1 = 成功折叠，out 写值；0 = 不可折叠
// ============================================================
ls_bit64 fold_const_int:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id,out:(ls_bit64*)out{
    or (id == 0) { return 0; };
    ls_bit64 k = get_ast_kind:p,id:id;

    or (k == AST_INT_LIT) {
        out[0] = get_ast_int:p,id:id;
        return 1;
    };

    or (k == AST_CAST) {
        ls_bit64 oper = get_ast_child1:p,id:id;
        return fold_const_int:s,p:p,id:oper,out:out;
    };

    or (k == AST_IDENT) {
        ls_bit64 np = get_ast_name_ptr:p,id:id;
        ls_bit64_size nl = get_ast_name_len:p,id:id;
        or (np == 0) { return 0; };
        SymTab *st = s.st;
        ls_bit64_symbol j = symtab_lookup:st,name_ptr:np,name_len:nl;
        or (j >= st.n_syms) { return 0; };
        ls_bit64 sk[] = st.sym_kind;
        or (sk[j] != SYM_CONST) { return 0; };
        ls_bit64 hc[] = st.sym_has_const;
        or (hc[j] != 1) { return 0; };
        ls_bit64 cv[] = st.sym_const_val;
        out[0] = cv[j];
        return 1;
    };

    or (k == AST_UNARY) {
        ls_bit64 uoper = get_ast_child1:p,id:id;
        ls_bit64 uop = get_ast_op:p,id:id;
        ls_bit64 v = 0;
        or ((fold_const_int:s,p:p,id:uoper,out:(&v)) != 1) { return 0; };
        or (uop == AST_OP_NEG) { out[0] = 0 - v; return 1; };
        or (uop == AST_OP_NOT) { out[0] = ~v; return 1; };
        or (uop == AST_OP_LNOT) {
            or (v == 0) { out[0] = 1; };
            or (v != 0) { out[0] = 0; };
            return 1;
        };
        return 0;
    };

    or (k == AST_BINARY) {
        ls_bit64 lid = get_ast_child1:p,id:id;
        ls_bit64 rid = get_ast_child2:p,id:id;
        ls_bit64 bop = get_ast_op:p,id:id;
        ls_bit64 a = 0;
        ls_bit64 b = 0;
        or ((fold_const_int:s,p:p,id:lid,out:(&a)) != 1) { return 0; };
        or ((fold_const_int:s,p:p,id:rid,out:(&b)) != 1) { return 0; };
        or (bop == AST_OP_ADD) { out[0] = a + b; return 1; };
        or (bop == AST_OP_SUB) { out[0] = a - b; return 1; };
        or (bop == AST_OP_MUL) { out[0] = a * b; return 1; };
        or (bop == AST_OP_DIV) {
            or (b == 0) { return 0; };
            or (b == 0 - 1) { out[0] = 0 - a; return 1; };
            out[0] = a / b;
            return 1;
        };
        or (bop == AST_OP_MOD) {
            or (b == 0) { return 0; };
            or (b == 0 - 1) { out[0] = 0; return 1; };
            out[0] = a % b;
            return 1;
        };
        or (bop == AST_OP_AND) { out[0] = a & b; return 1; };
        or (bop == AST_OP_OR) { out[0] = a | b; return 1; };
        or (bop == AST_OP_XOR) { out[0] = a ^ b; return 1; };
        or (bop == AST_OP_SHL) { out[0] = a << b; return 1; };
        or (bop == AST_OP_SHR) { out[0] = a >> b; return 1; };
        or (1) { return 0; };
    };

    return 0;
}


// ★ 2026-12-16（对齐 C 版 check_div_const_guard）：除零 / 溢除编译期拦截
//   返回 1 = 已报错（调用方中断类型推导）；0 = 放行
ls_bit64 check_div_const_guard_s:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id{
    or (id == 0) { return 0; };
    or ((get_ast_kind:p,id:id) != AST_BINARY) { return 0; };
    ls_bit64 op = get_ast_op:p,id:id;
    or (op != AST_OP_DIV && op != AST_OP_MOD) { return 0; };

    ls_bit64 rhs_id = get_ast_child2:p,id:id;
    ls_bit64 dv = 0;
    or ((fold_const_int:s,p:p,id:rhs_id,out:(&dv)) != 1) { return 0; };

    // ① 除零 / 模零：被除数是什么都不重要
    or (dv == 0) {
        ls_bit64 _dl = get_ast_line:p,id:id;
        ls_bit64 _dc = get_ast_col:p,id:id;
        ls_bit64 dmsg = as_lit:"除数为 0，编译期已可判定（会产生除零异常）";
        sema_add_error:s,line:_dl,col:_dc,msg_ptr:dmsg,msg_len:69;
        return 1;
    };

    // ② 溢除：被除数、除数都是编译期常量、且恰好是 INT64_MIN / -1
    or (dv == 0 - 1) {
        ls_bit64 lhs_id = get_ast_child1:p,id:id;
        ls_bit64 nv = 0;
        or ((fold_const_int:s,p:p,id:lhs_id,out:(&nv)) == 1 && nv == 0x8000000000000000) {
            ls_bit64 _ol = get_ast_line:p,id:id;
            ls_bit64 _oc = get_ast_col:p,id:id;
            or (op == AST_OP_DIV) {
                ls_bit64 om1 = as_lit:"有符号除法溢出，编译期已可判定（INT64_MIN / -1）";
                sema_add_error:s,line:_ol,col:_oc,msg_ptr:om1,msg_len:78;
                return 1;
            };
            or (op == AST_OP_MOD) {
                ls_bit64 om2 = as_lit:"有符号取模溢出，编译期已可判定（INT64_MIN % -1）";
                sema_add_error:s,line:_ol,col:_oc,msg_ptr:om2,msg_len:78;
                return 1;
            } or (1) { return 0; };
        };
    };
    return 0;
}


TypeStr * check_binary_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id{
    ls_bit64 lhs_id = get_ast_child1:p,id:id;
    ls_bit64 rhs_id = get_ast_child2:p,id:id;
    ls_bit64 op = get_ast_op:p,id:id;

    TypeStr *lhs = check_expr:s,p:p,id:lhs_id;
    TypeStr *rhs = check_expr:s,p:p,id:rhs_id;

    // ★ 2026-12-16（对齐 C 版 §1.3）：除零 / 溢除 编译期拦截
    or ((op == AST_OP_DIV || op == AST_OP_MOD) && (check_div_const_guard_s:s,p:p,id:id) == 1) {
        ls_bit64 _db = cs_ty_ls_bit64:;
        return make_type_str:_db,len:8,depth:0,is_float:0,is_struct:0;
    };

    // ★ 2026-12-16（对齐 C 版 check_binary）：谁的成员谁判断 —— 不允许跨枚举运算
    //   两侧都是枚举且类型名不同 → 报「枚举数据类型不匹配」；枚举与普通整数混算放行
    {
        ls_bit64 lep = 0;
        ls_bit64 lel = 0;
        ls_bit64 le_has = sema_expr_enum_type:s,p:p,id:lhs_id,out_ptr:(&lep),out_len:(&lel);
        ls_bit64 rep = 0;
        ls_bit64 rel = 0;
        ls_bit64 re_has = sema_expr_enum_type:s,p:p,id:rhs_id,out_ptr:(&rep),out_len:(&rel);
        or (le_has == 1 && re_has == 1) {
            ls_bit64 _seq = 1;
            or (lel != rel) { _seq = 0; };
            or (lel == rel) {
                ls_bit64 _sres = str_eq:lep,len:lel,lit:rep,lit_len:rel;
                or (_sres == 0) { _seq = 0; };
            };
            or (_seq == 0) {
                ls_bit64 _el2 = get_ast_line:p,id:id;
                ls_bit64 _ec2 = get_ast_col:p,id:id;
                ls_bit64 _em2 = as_lit:"枚举数据类型不匹配";
                sema_add_error:s,line:_el2,col:_ec2,msg_ptr:_em2,msg_len:24;
                ls_bit64 _eb2 = cs_ty_ls_bit64:;
                return make_type_str:_eb2,len:8,depth:0,is_float:0,is_struct:0;
            };
        };
    }

    // ★ 2026-12-16（对齐 C 版 sema.c:970）：指针铁律 —— 指针参与算术/比较
    {
        ls_bit64 ldep = 0;
        ls_bit64 rdep = 0;
        or (lhs != 0) { ldep = lhs.depth; };
        or (rhs != 0) { rdep = rhs.depth; };
        ls_bit64 p_is_cmp = 0;
        or (op == AST_OP_LT || op == AST_OP_GT || op == AST_OP_LE || op == AST_OP_GE) { p_is_cmp = 1; };
        ls_bit64 p_is_arith = 0;
        or (op == AST_OP_ADD || op == AST_OP_SUB || op == AST_OP_MUL || op == AST_OP_DIV || op == AST_OP_MOD) { p_is_arith = 1; };
        // 指针 + 指针（算术）→ 报错
        or (p_is_arith == 1 && ldep > 0 && rdep > 0) {
            ls_bit64 _bl = get_ast_line:p,id:id;
            ls_bit64 _bc = get_ast_col:p,id:id;
            ls_bit64 _bm = as_lit:"指针与指针之间不能做运算（两个都是地址，指针的指针封顶在二级）";
            sema_add_error:s,line:_bl,col:_bc,msg_ptr:_bm,msg_len:84;
        };
        // 指针 与 值 比较大小 → 报错
        or (p_is_cmp == 1 && (ldep > 0) != (rdep > 0)) {
            ls_bit64 _bl2 = get_ast_line:p,id:id;
            ls_bit64 _bc2 = get_ast_col:p,id:id;
            ls_bit64 _bm2 = as_lit:"指针与值之间不能比较大小（指针是地址，值不是）";
            sema_add_error:s,line:_bl2,col:_bc2,msg_ptr:_bm2,msg_len:57;
        };
    }

    or (op == AST_OP_EQ || op == AST_OP_NE || op == AST_OP_LT || op == AST_OP_GT ||
        op == AST_OP_LE || op == AST_OP_GE || op == AST_OP_LAND || op == AST_OP_LOR) {
        ls_bit64 _hv353 = cs_ty_ls_bool:;
        return make_type_str:_hv353,len:7,depth:0,is_float:0,is_struct:0;
    };

    ls_bit64 lb = type_bits:lhs;
    ls_bit64 rb = type_bits:rhs;
    or (lb >= rb) { return lhs; };
    return rhs;
}


TypeStr * check_unary_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id{
    ls_bit64 operand_id = get_ast_child1:p,id:id;
    ls_bit64 op = get_ast_op:p,id:id;
    TypeStr *operand = check_expr:s,p:p,id:operand_id;
    or (op == AST_OP_LNOT) {
        ls_bit64 _hv354 = cs_ty_ls_bool:;
        return make_type_str:_hv354,len:7,depth:0,is_float:0,is_struct:0;
    };
    return operand;
}


// ============================================================
// S3.4: check_member / check_subscript / check_addr / check_deref
// ============================================================

TypeStr * check_deref_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id{
    ls_bit64 operand_id = get_ast_child1:p,id:id;
    TypeStr *t = check_expr:s,p:p,id:operand_id;
    ls_bit64 _hv432 = cs_ty_ls_bit64:;
    or (t == 0) { return make_type_str:_hv432,len:8,depth:0,is_float:0,is_struct:0; };
    or (t.depth == 0) {
        // cannot dereference non-pointer
        ls_bit64 _hv53 = get_ast_line:p,id:id;
        ls_bit64 _hv54 = get_ast_col:p,id:id;
        ls_bit64 _hv186 = as_lit:"不能对非指针解引用";
        sema_add_error:s,line:_hv53,col:_hv54,msg_ptr:_hv186,msg_len:27;
        ls_bit64 _hv356 = cs_ty_ls_bit64:;
        return make_type_str:_hv356,len:8,depth:0,is_float:0,is_struct:0;
    };
    return make_type_str:(t.ptr),len:(t.len),depth:(t.depth - 1),is_float:(t.is_float),is_struct:(t.is_struct);
}


ls_bit64 check_addr_stars:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id,operand_id:(ls_bit64)operand_id{
    // 数 operand 外层连续 AST_DEREF 的个数（即 & 后写了几个 *）
    ls_bit64 nstars = 0;
    ls_bit64 base = operand_id;
    ls_bit64 walking = 1;
    loop (; walking == 1 ; ; ;) {
        or (base == 0) { walking = 0; } or ((get_ast_kind:p,id:base) != AST_DEREF) { walking = 0; } or (1) {
            nstars = nstars + 1;
            base = get_ast_child1:p,id:base;
        };
    };
    or (base == 0) { return 0; };
    or ((get_ast_kind:p,id:base) != AST_IDENT) { return 0; };
    ls_bit64 bn_ptr = get_ast_name_ptr:p,id:base;
    ls_bit64_size bn_len = get_ast_name_len:p,id:base;
    SymTab *btab = s.st;
    ls_bit64_symbol bj = symtab_lookup:btab,name_ptr:bn_ptr,name_len:bn_len;
    or (bj >= btab.n_syms) { return 0; };
    ls_bit64 btn[] = btab.sym_type_node;
    ls_bit64 btnode = btn[bj];
    or (btnode == 0) { return 0; };
    or ((get_ast_kind:p,id:btnode) != AST_TYPE) { return 0; };
    ls_bit64 bflags = get_ast_flags:p,id:btnode;
    ls_bit64 pd = (bflags & AST_FLAG_TYPE_PTR_DEPTH_MASK);
    ls_bit64 gnp = get_ast_name_ptr:p,id:btnode;
    ls_bit64 gnl = get_ast_name_len:p,id:btnode;
    ls_bit64 is_generic = 0;
    ls_bit64 _hv187 = as_lit:"ls_mem";
    or (gnp != 0 && gnl == 6 && (str_eq:gnp,len:6,lit:_hv187,lit_len:6) == 1) { is_generic = 1; };
    ls_bit64 eff = pd;
    or (is_generic == 1 && pd > 0) { eff = 1; };
    or (eff == 0) { return 0; };
    or (nstars == eff) { return 0; };
    ls_bit64 _hv188 = as_lit:"取指针地址时 `*` 数必须写满：'";
    ls_bit64 _hv189 = as_lit:"' 的 `*` 数量与指针级数不符（禁止缺省刻扣）";
    ls_bit64 _hv450 = as_lit:"取指针地址时 `*` 数必须写满：'";
    ls_bit64 _hv362 = ls_strlen:_hv450;
    ls_bit64 _hv451 = as_lit:"' 的 `*` 数量与指针级数不符（禁止缺省刻扣）";
    ls_bit64 _hv364 = ls_strlen:_hv451;
    ErrMsg *hm = make_err_msg:p,prefix_ptr:_hv188,prefix_len:_hv362,name_ptr:bn_ptr,name_len:bn_len,suffix_ptr:_hv189,suffix_len:_hv364;
    ls_bit64 _hv55 = get_ast_line:p,id:id;
    ls_bit64 _hv56 = get_ast_col:p,id:id;
    ls_bit64 _hv190 = as_lit:"解引用的 `*` 数量与指针级数不符（禁止缺省刻扣）";
    ls_bit64 _hv452 = as_lit:"解引用的 `*` 数量与指针级数不符（禁止缺省刻扣）";
    ls_bit64 _hv365 = ls_strlen:_hv452;
    sema_add_error_ex:s,line:_hv55,col:_hv56,msg_ptr:_hv190,msg_len:_hv365,hint_ptr:(hm.ptr),hint_len:(hm.len);
    return 0;
}


TypeStr * check_addr_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id{
    ls_bit64 operand_id = get_ast_child1:p,id:id;
    // 连山铁律：const 出现即全冻结，不许取 const 的地址绕保护
    or (operand_id != 0 && (get_ast_kind:p,id:operand_id) == AST_IDENT) {
        ls_bit64 an_ptr = get_ast_name_ptr:p,id:operand_id;
        ls_bit64_size an_len = get_ast_name_len:p,id:operand_id;
        SymTab *atab = s.st;
        ls_bit64_symbol aj = symtab_lookup:atab,name_ptr:an_ptr,name_len:an_len;
        or (aj < atab.n_syms) {
            ls_bit64 ak[] = atab.sym_kind;
            or (ak[aj] == SYM_CONST) {
                ls_bit64 _hv191 = as_lit:"不能对 const '";
                ls_bit64 _hv192 = as_lit:"' 取地址（const 声明一律不可改）";
                ErrMsg *m = make_err_msg:p,prefix_ptr:_hv191,prefix_len:17,name_ptr:an_ptr,name_len:an_len,suffix_ptr:_hv192,suffix_len:44;
                ls_bit64 _g2608l = get_ast_line:p,id:id;
                ls_bit64 _g2608c = get_ast_col:p,id:id;
                sema_add_error:s,line:_g2608l,col:_g2608c,msg_ptr:(m.ptr),msg_len:(m.len);
                ls_bit64 _hv357 = cs_ty_ls_bit64:;
                return make_type_str:_hv357,len:8,depth:0,is_float:0,is_struct:0;
            };
        };
    };
    TypeStr *t = check_expr:s,p:p,id:operand_id;
    ls_bit64 _hv433 = cs_ty_ls_bit64:;
    or (t == 0) { return make_type_str:_hv433,len:8,depth:0,is_float:0,is_struct:0; };
    // ★ 2026-12-02（对齐 C 严格模式 · 禁止缺省刻扣）：& 后 * 数必须等于变量指针级数
    check_addr_stars:s,p:p,id:id,operand_id:operand_id;
    return make_type_str:(t.ptr),len:(t.len),depth:(t.depth + 1),is_float:(t.is_float),is_struct:(t.is_struct);
}


TypeStr * check_subscript_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id{
    ls_bit64 arr_id = get_ast_child1:p,id:id;
    ls_bit64 idx_id = get_ast_child2:p,id:id;
    // 检查下标表达式（递归）
    check_expr:s,p:p,id:idx_id;

    TypeStr *arr_ts = check_expr:s,p:p,id:arr_id;
    ls_bit64 _hv434 = cs_ty_ls_bit64:;
    or (arr_ts == 0) { return make_type_str:_hv434,len:8,depth:0,is_float:0,is_struct:0; };
    // S3.4b 简化：数组（depth=0，非指针）返回元素类型（arr_ts 本身）
    or (arr_ts.depth == 0) {
        return make_type_str:(arr_ts.ptr),len:(arr_ts.len),depth:0,is_float:(arr_ts.is_float),is_struct:(arr_ts.is_struct);
    };
    return make_type_str:(arr_ts.ptr),len:(arr_ts.len),depth:(arr_ts.depth - 1),is_float:(arr_ts.is_float),is_struct:(arr_ts.is_struct);
}


// ★ 2026-12-16（对齐 C 版）：`(*p).x` —— 成员访问的基可以是任意表达式
//   （解引用 / 数组元素 / 调用…）。IDENT 走符号表；其余走 check_expr。
TypeStr * check_member_base_ts:(Sema*)s,p:(Parser*)p,base_id:(ls_bit64)base_id{
    SymTab *tab = s.st;
    ls_bit64 _hv361b = cs_ty_ls_bit64:;
    or ((get_ast_kind:p,id:base_id) != AST_IDENT) {
        TypeStr *bt9 = check_expr:s,p:p,id:base_id;
        or (bt9 == 0) { return make_type_str:_hv361b,len:8,depth:0,is_float:0,is_struct:0; };
        return bt9;
    };
    ls_bit64 bname_ptr = get_ast_name_ptr:p,id:base_id;
    ls_bit64_size bname_len = get_ast_name_len:p,id:base_id;
    ls_bit64_symbol j = symtab_lookup:tab,name_ptr:bname_ptr,name_len:bname_len;
    or (j >= tab.n_syms) {
        return make_type_str:_hv361b,len:8,depth:0,is_float:0,is_struct:0;
    };
    ls_bit64 stn[] = tab.sym_type_node;
    ls_bit64 tnode = stn[j];
    TypeStr *bts = type_from_ast:p,st:tab,type_node:tnode;
    return bts;
}

TypeStr * check_member_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id{
    ls_bit64 base_id = get_ast_child1:p,id:id;
    SymTab *tab = s.st;
    TypeStr *base_ts = check_member_base_ts:s,p:p,base_id:base_id;
    ls_bit64 _hv435 = cs_ty_ls_bit64:;
    or (base_ts == 0) { return make_type_str:_hv435,len:8,depth:0,is_float:0,is_struct:0; };

    // 查 struct 定义（base_ts.is_struct 为真）
    // 但 base 可能是指针（p 是 Point*，p.x 走 (*p).x）
    // 简化：只支持 Point p 实体（is_struct=1, depth=0）
    // 或 Point* p（is_struct=1, depth=1，S3.4 简化只支持实体）
    or (base_ts.is_struct == 0) {
        /* v2.0：跨模块时 sym_type_node 属于另一个 Parser，这里查不出
         *   真实类型。原实现直接报错 → 大量误报。改为宽容放行：
         *   只有当 base 类型能确认「非结构体且非未知」时才报。 */
                                    ls_bit64 _hv194 = as_lit:"ls_bit64";
        ls_bit64 unknown = (base_ts.len == 8 &&
                            (str_eq:(base_ts.ptr),len:8,lit:_hv194,lit_len:8) == 1);
        or (unknown == 0) {
            ls_bit64 _hv59 = get_ast_line:p,id:id;
            ls_bit64 _hv60 = get_ast_col:p,id:id;
            ls_bit64 _hv195 = as_lit:"对非结构体做成员访问";
            sema_add_error:s,line:_hv59,col:_hv60,msg_ptr:_hv195,msg_len:30;
        };
        ls_bit64 _hv363 = cs_ty_ls_bit64:;
        return make_type_str:_hv363,len:8,depth:0,is_float:0,is_struct:0;
    };

    // 查 struct 类型符号
    ls_bit64_symbol tsym = symtab_lookup_global:tab,name_ptr:base_ts.ptr,name_len:base_ts.len;

    ls_bit64 _hv436 = cs_ty_ls_bit64:;
    or (tsym >= tab.n_syms) { return make_type_str:_hv436,len:8,depth:0,is_float:0,is_struct:0; };
    ls_bit64 sk[] = tab.sym_kind;
    ls_bit64 _hv437 = cs_ty_ls_bit64:;
    or (sk[tsym] != SYM_TYPE) { return make_type_str:_hv437,len:8,depth:0,is_float:0,is_struct:0; };

    // 字段名
    ls_bit64 fname_ptr = get_ast_name_ptr:p,id:id;
    ls_bit64_size fname_len = get_ast_name_len:p,id:id;

    // ★ 2026-12-09 跨模块根治：查预计算字段布局表（不碰 AST id）
    ls_bit64 tnf[] = tab.sym_n_fields;
    ls_bit64 nf = tnf[tsym];
    ls_bit64 _hv438 = cs_ty_ls_bit64:;
    or (nf == 0) {
        // 无预计算布局：退回旧路径（同模块未预计算的结构体，容错）
        ls_bit64 sn[] = tab.sym_node;
        ls_bit64 struct_node = sn[tsym];
        or (struct_node == 0) { return make_type_str:_hv438,len:8,depth:0,is_float:0,is_struct:0; };
        return check_member_legacy:s,p:p,tab:tab,struct_node:struct_node,id:id,fname_ptr:fname_ptr,fname_len:fname_len;
    };
    ls_bit64 sfb[] = tab.sym_field_base;
    ls_bit64 base = sfb[tsym];
    ls_bit64 fptr[] = tab.field_name_ptr;
    ls_bit64 flen[] = tab.field_name_len;
    ls_bit64 ftp[]  = tab.field_type_ptr;
    ls_bit64 ftl[]  = tab.field_type_len;
    ls_bit64 fdp[]  = tab.field_type_depth;
    ls_bit64 fif[]  = tab.field_type_is_float;
    ls_bit64 fis[]  = tab.field_type_is_struct;
    ls_bit64 fi = 0;
    loop (; fi < nf ; fi = fi + 1 ;0;) {
        ls_bit64 k = base + fi;
        or (flen[k] == fname_len) {
            or ((str_eq:(fptr[k]),len:fname_len,lit:fname_ptr,lit_len:fname_len) == 1) {
                return make_type_str:(ftp[k]),len:(ftl[k]),depth:(fdp[k]),is_float:(fif[k]),is_struct:(fis[k]);
            };
        };
    };


    // 字段不存在
    ls_bit64 _hv61 = get_ast_line:p,id:id;
    ls_bit64 _hv62 = get_ast_col:p,id:id;
    ls_bit64 _hv196 = as_lit:"结构体中没有该字段";
    sema_add_error:s,line:_hv61,col:_hv62,msg_ptr:_hv196,msg_len:27;
    ls_bit64 _hv367 = cs_ty_ls_bit64:;
    return make_type_str:_hv367,len:8,depth:0,is_float:0,is_struct:0;
}


// ★ 2026-12-09：旧路径（无预计算布局时容错），同模块结构体 AST 遍历
TypeStr * check_member_legacy:(Sema*)s,p:(Parser*)p,tab:(SymTab*)tab,struct_node:(ls_bit64)struct_node,id:(ls_bit64)id,fname_ptr:(ls_bit64)fname_ptr,fname_len:(ls_bit64)fname_len{
    ls_bit64 nf = ast_child_count:p,id:struct_node;
    ls_bit64 fi = 0;
    loop (; fi < nf ; fi = fi + 1 ;0;) {
        ls_bit64 f = ast_child:p,id:struct_node,i:fi;
        or ((get_ast_kind:p,id:f) == AST_VAR_DECL) {
            ls_bit64 fn_ptr = get_ast_name_ptr:p,id:f;
            ls_bit64_size fn_len = get_ast_name_len:p,id:f;
            or (fn_len == fname_len) {
                or ((str_eq:fn_ptr,len:fn_len,lit:fname_ptr,lit_len:fname_len) == 1) {
                    ls_bit64 ftype = get_ast_child1:p,id:f;
                    return type_from_ast:p,st:tab,type_node:ftype;
                };
            };
        };
    };
    ls_bit64 _hv61 = get_ast_line:p,id:id;
    ls_bit64 _hv62 = get_ast_col:p,id:id;
    ls_bit64 _hv196 = as_lit:"结构体中没有该字段";
    sema_add_error:s,line:_hv61,col:_hv62,msg_ptr:_hv196,msg_len:27;
    ls_bit64 _hv367 = cs_ty_ls_bit64:;
    return make_type_str:_hv367,len:8,depth:0,is_float:0,is_struct:0;
}



TypeStr * check_expr:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id{
    ls_bit64 _hv439 = cs_ty_ls_bit64:;
    or (id == 0) { return make_type_str:_hv439,len:8,depth:0,is_float:0,is_struct:0; };
    ls_bit64 cnt = p.ast_count;
    or (id >= cnt) {
        return make_type_str:_hv439,len:8,depth:0,is_float:0,is_struct:0;
    };
    ls_bit64 k = get_ast_kind:p,id:id;

    or (k == AST_INT_LIT) {ls_bit64 _hv440 = cs_ty_int_lit:; return make_type_str:_hv440,len:10,depth:0,is_float:0,is_struct:0; }
    or (k == AST_FLOAT_LIT) {ls_bit64 _hv441 = cs_ty_f64:; return make_type_str:_hv441,len:19,depth:0,is_float:1,is_struct:0; }
    or (k == AST_STRING_LIT) {ls_bit64 _hv442 = cs_ty_ls_bit64:; return make_type_str:_hv442,len:8,depth:0,is_float:0,is_struct:0; }
    or (k == AST_IDENT) {
        ls_bit64 name_ptr = get_ast_name_ptr:p,id:id;
        ls_bit64_size name_len = get_ast_name_len:p,id:id;

        ls_bit64 _hv197 = as_lit:"LS_TRUE";
        ls_bit64 _hv198 = as_lit:"LS_FALSE";
        ls_bit64 _hv199 = as_lit:"LS_UNKNOWN";
        or ((str_eq:name_ptr,len:name_len,lit:_hv197,lit_len:7) == 1 ||
            (str_eq:name_ptr,len:name_len,lit:_hv198,lit_len:8) == 1 ||
            (str_eq:name_ptr,len:name_len,lit:_hv199,lit_len:10) == 1) {
            ls_bit64 _hv372 = cs_ty_ls_bool:;
            return make_type_str:_hv372,len:7,depth:0,is_float:0,is_struct:0;
        };

        SymTab *tab = s.st;
        ls_bit64_symbol j = symtab_lookup:tab,name_ptr:name_ptr,name_len:name_len;
        or (j >= tab.n_syms) {
            // 报错（对齐 C 版 check_ident）
            ls_bit64 line = get_ast_line:p,id:id;
            ls_bit64 col = get_ast_col:p,id:id;
            ls_bit64 _hv200 = as_lit:"未定义的标识符 '";
            ls_bit64 _hv201 = as_lit:"'";
            ErrMsg *msg = make_err_msg:p,prefix_ptr:_hv200,prefix_len:23,name_ptr:name_ptr,name_len:name_len,suffix_ptr:_hv201,suffix_len:1;
            sema_add_error:s,line:line,col:col,msg_ptr:msg.ptr,msg_len:msg.len;
            ls_bit64 _hv373 = cs_ty_ls_bit64:;
            return make_type_str:_hv373,len:8,depth:0,is_float:0,is_struct:0;
        };

        // ★ 2026-12-18（对齐 C 版 check_ident / 321·322）：跨模块私有全局变量
        //   （vis==0 且定义模块不是当前模块）→ 视同未定义。
        ls_bit64 _skv2[] = tab.sym_kind;
        ls_bit64 _smv2[] = tab.sym_module;
        ls_bit64 _svv2[] = tab.sym_vis;
        or ((_skv2[j] == SYM_VAR || _skv2[j] == SYM_CONST) && _svv2[j] == 0 && _smv2[j] != 0 - 1 && _smv2[j] != tab.cur_module) {
            ls_bit64 line2 = get_ast_line:p,id:id;
            ls_bit64 col2 = get_ast_col:p,id:id;
            ls_bit64 _hv230 = as_lit:"未定义的标识符 '";
            ls_bit64 _hv231 = as_lit:"'";
            ErrMsg *msg2 = make_err_msg:p,prefix_ptr:_hv230,prefix_len:23,name_ptr:name_ptr,name_len:name_len,suffix_ptr:_hv231,suffix_len:1;
            sema_add_error:s,line:line2,col:col2,msg_ptr:msg2.ptr,msg_len:msg2.len;
            ls_bit64 _hv373b = cs_ty_ls_bit64:;
            return make_type_str:_hv373b,len:8,depth:0,is_float:0,is_struct:0;
        };

        ls_bit64 stn[] = tab.sym_type_node;
        ls_bit64 type_node = stn[j];
        return type_from_ast:p,st:tab,type_node:type_node;
    }
    or (k == AST_BINARY) { return check_binary_t:s,p:p,id:id; }
    or (k == AST_UNARY) { return check_unary_t:s,p:p,id:id; }
    or (k == AST_CALL) {
        check_call_t:s,p:p,id:id;
        ls_bit64 _hv374 = cs_ty_ls_bit64:;
        return make_type_str:_hv374,len:8,depth:0,is_float:0,is_struct:0;
    }
    or (k == AST_CALL_CONTRACT) {
        return check_call_contract_t:s,p:p,id:id;
    }
    or (k == AST_MEMBER_ACCESS) { return check_member_t:s,p:p,id:id; }
    or (k == AST_ADDR) { return check_addr_t:s,p:p,id:id; }
    or (k == AST_DEREF) { return check_deref_t:s,p:p,id:id; }
    or (k == AST_ARRAY_SUBSCRIPT) { return check_subscript_t:s,p:p,id:id; };
    ls_bit64 _hv375 = cs_ty_ls_bit64:;
    return make_type_str:_hv375,len:8,depth:0,is_float:0,is_struct:0;
}


// ============================================================
// S3.2: check_assign
// ============================================================
// ★ 2026-12-16：对齐 C 版 eval_const_int（sema.c:558）：只认字面量/一元/二元，
//   **不认** AST_IDENT（const 标识符）和 AST_CAST。返回 1=折叠成功，0=不可折叠。
ls_bit64 eval_const_int_lit:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id,out:(ls_bit64*)out{
    or (id == 0) { return 0; };
    ls_bit64 k = get_ast_kind:p,id:id;
    or (k == AST_INT_LIT) { out[0] = get_ast_int:p,id:id; return 1; };
    or (k == AST_UNARY) {
        ls_bit64 uo = get_ast_child1:p,id:id;
        ls_bit64 uop = get_ast_op:p,id:id;
        ls_bit64 v = 0;
        or ((eval_const_int_lit:s,p:p,id:uo,out:(&v)) != 1) { return 0; };
        or (uop == AST_OP_NEG) { out[0] = 0 - v; return 1; };
        or (uop == AST_OP_NOT) { out[0] = ~v; return 1; };
        or (uop == AST_OP_LNOT) { or (v == 0) { out[0] = 1; }; or (v != 0) { out[0] = 0; }; return 1; };
        return 0;
    };
    or (k == AST_BINARY) {
        ls_bit64 bl = get_ast_child1:p,id:id;
        ls_bit64 br = get_ast_child2:p,id:id;
        ls_bit64 bop = get_ast_op:p,id:id;
        ls_bit64 a = 0;
        ls_bit64 b = 0;
        or ((eval_const_int_lit:s,p:p,id:bl,out:(&a)) != 1) { return 0; };
        or ((eval_const_int_lit:s,p:p,id:br,out:(&b)) != 1) { return 0; };
        or (bop == AST_OP_ADD) { out[0] = a + b; return 1; };
        or (bop == AST_OP_SUB) { out[0] = a - b; return 1; };
        or (bop == AST_OP_MUL) { out[0] = a * b; return 1; };
        or (bop == AST_OP_DIV) { or (b == 0) { return 0; }; out[0] = a / b; return 1; };
        or (bop == AST_OP_MOD) { or (b == 0) { return 0; }; out[0] = a % b; return 1; };
        or (bop == AST_OP_AND) { out[0] = a & b; return 1; };
        or (bop == AST_OP_OR) { out[0] = a | b; return 1; };
        or (bop == AST_OP_XOR) { out[0] = a ^ b; return 1; };
        or (bop == AST_OP_SHL) { out[0] = a << b; return 1; };
        or (bop == AST_OP_SHR) { out[0] = a >> b; return 1; };
        return 0;
    };
    return 0;
}

ls_bit64 check_assign_s32:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id{
    ls_bit64 lhs_id = get_ast_child1:p,id:id;
    ls_bit64 rhs_id = get_ast_child2:p,id:id;
    ls_bit64 op = get_ast_op:p,id:id;

    // ★ 2026-12-16（对齐 C 版 sema.c:4022 指针铁律）：
    //   `a = t;` / `b = p;`（两侧都是指针变量）一律禁止 —— 指针的指针封顶在二级
    or ((get_ast_kind:p,id:lhs_id) == AST_IDENT && (get_ast_kind:p,id:rhs_id) == AST_IDENT) {
        ls_bit64 iln_ptr = get_ast_name_ptr:p,id:lhs_id;
        ls_bit64 iln_len = get_ast_name_len:p,id:lhs_id;
        ls_bit64 irn_ptr = get_ast_name_ptr:p,id:rhs_id;
        ls_bit64 irn_len = get_ast_name_len:p,id:rhs_id;
        SymTab *ptab = s.st;
        ls_bit64_symbol pj1 = symtab_lookup:ptab,name_ptr:iln_ptr,name_len:iln_len;
        ls_bit64_symbol pj2 = symtab_lookup:ptab,name_ptr:irn_ptr,name_len:irn_len;
        ls_bit64 p_iron = 0;
        ls_bit64 p_ld = 0;
        ls_bit64 p_rd = 0;
        or (pj1 < ptab.n_syms && pj2 < ptab.n_syms) {
            ls_bit64 *ptn[] = ptab.sym_type_node;
            or (ptn[pj1] != 0) {
                TypeStr *lts = type_from_ast:p,st:ptab,type_node:ptn[pj1];
                p_ld = lts.depth;
            };
            or (ptn[pj2] != 0) {
                TypeStr *rts = type_from_ast:p,st:ptab,type_node:ptn[pj2];
                p_rd = rts.depth;
            };
        };
        or (p_ld > 0 && p_rd > 0) { p_iron = 1; };
        or (p_iron == 1) {
            ls_bit64 _hv500 = get_ast_line:p,id:id;
            ls_bit64 _hv501 = get_ast_col:p,id:id;
            ls_bit64 _hv502 = as_lit:"指针不能直接赋给指针（两个都是地址，指针的指针封顶在二级）。要传给下一级请走函数传参";
            ls_bit64 _hv503 = as_lit:"指针不能直接赋给指针（两个都是地址，指针的指针封顶在二级）。要传给下一级请走函数传参";
            ls_bit64 _hv504 = ls_strlen:_hv503;
            sema_add_error:s,line:_hv500,col:_hv501,msg_ptr:_hv502,msg_len:_hv504;
        };
    };

    // a[i] = ...：连山铁律，const 数组元素不可改
    or ((get_ast_kind:p,id:lhs_id) == AST_ARRAY_SUBSCRIPT) {
        ls_bit64 abase = get_ast_child1:p,id:lhs_id;
        or (abase != 0 && (get_ast_kind:p,id:abase) == AST_IDENT) {
            ls_bit64 cn_ptr = get_ast_name_ptr:p,id:abase;
            ls_bit64_size cn_len = get_ast_name_len:p,id:abase;
            SymTab *ctab = s.st;
            ls_bit64_symbol cj = symtab_lookup:ctab,name_ptr:cn_ptr,name_len:cn_len;
            or (cj < ctab.n_syms) {
                ls_bit64 ck[] = ctab.sym_kind;
                or (ck[cj] == SYM_CONST) {
                    ls_bit64 _hv202 = as_lit:"不能修改 const '";
                    ls_bit64 _hv203 = as_lit:"'（const 数组的元素不可改）";
                    ErrMsg *m2 = make_err_msg:p,prefix_ptr:_hv202,prefix_len:20,name_ptr:cn_ptr,name_len:cn_len,suffix_ptr:_hv203,suffix_len:37;
                    ls_bit64 _hv461 = get_ast_line:p,id:id;
                    ls_bit64 _hv462 = get_ast_col:p,id:id;
                    sema_add_error:s,line:_hv461,col:_hv462,msg_ptr:(m2.ptr),msg_len:(m2.len);
                };
            };
        };
    };

    // ★ 2026-12-16（对齐 C 版 sema.c:3764 §4.9 / A-14 / A-15）：
    //   数组元素写「负字面量」或「超宽字面量」→ 编译报错，不静默截断
    or ((get_ast_kind:p,id:lhs_id) == AST_ARRAY_SUBSCRIPT && op == AST_OP_ASSIGN) {
        TypeStr *ets = check_expr:s,p:p,id:lhs_id;
        ls_bit64 ew = 0;
        or (ets != 0) { ew = sema_type_width:(ets.ptr),tl:(ets.len); };
        ls_bit64 rk = 0;
        or (rhs_id != 0) { rk = get_ast_kind:p,id:rhs_id; };
        // A-15：负字面量 / 负数常量表达式（AST_CAST 放行）
        // ★ 对齐 C 版 sema.c:3776 用的是 eval_const_int（只认字面量/一元/二元,
        //   **不认** AST_IDENT/const）—— 之前自举版误用 fold_const_int（认 IDENT
        //   常量），导致编自举源码时 `arr[i] = IR_SLOT_NONE` 被折成 -1 报错（自举链
        //   bin/bin2/bin4 交替失败）。改回 C 版语义。
        or (rk != AST_CAST && rhs_id != 0) {
            ls_bit64 nv_15 = 0;
            ls_bit64 ok_15 = eval_const_int_lit:s,p:p,id:rhs_id,out:(&nv_15);
            or (ok_15 == 1 && (nv_15 & 0x8000000000000000) != 0) {
                ls_bit64 _wl1 = get_ast_line:p,id:id;
                ls_bit64 _wc1 = get_ast_col:p,id:id;
                ls_bit64 _wm1 = as_lit:"数组声明的类型与写入类型不匹配（负数/小数是有符号的，请先强转，如 (ls_bit8)-1）";
                sema_add_error:s,line:_wl1,col:_wc1,msg_ptr:_wm1,msg_len:105;
            };
        };
        // A-14：整数字面量超宽（按元素宽度判范围）
        or (rk == AST_INT_LIT && ew > 0 && ew < 8) {
            ls_bit64 rv2 = get_ast_int:p,id:rhs_id;
            ls_bit64 bits = ew * 8;
            ls_bit64 hi = 0;
            // 无符号 hi = 2^bits - 1；有符号 hi 同（C 版）：-2^(bits-1) .. 2^bits-1
            hi = (1 << bits) - 1;
            ls_bit64 rv_ok = 1;
            or (rv2 > hi) { rv_ok = 0; };
            or (rv_ok == 0) {
                ls_bit64 _wl2 = get_ast_line:p,id:id;
                ls_bit64 _wc2 = get_ast_col:p,id:id;
                ls_bit64 _wm2 = as_lit:"宽值将写入窄位中，请自行截断相等后赋值。";
                sema_add_error:s,line:_wl2,col:_wc2,msg_ptr:_wm2,msg_len:57;
            };
        };
    };

    // ★ 2026-12-16（对齐 C 版 1033）：已绑定的柔性数组再 a = ls_alloc(...) → 重复申领报错
    or ((get_ast_kind:p,id:lhs_id) == AST_IDENT && op == AST_OP_ASSIGN) {
        ls_bit64 fnp_f = get_ast_name_ptr:p,id:lhs_id;
        ls_bit64 fnl_f = get_ast_name_len:p,id:lhs_id;
        ls_bit64 fi_f = flex_find:s,name_ptr:fnp_f,name_len:fnl_f;
        or (fi_f != 0 - 1) {
            ls_bit64 *fib_f[] = s.flex_is_bound;
            ls_bit64 is_alloc_call = 0;
            or (rhs_id != 0 && (get_ast_kind:p,id:rhs_id) == AST_CALL) {
                ls_bit64 fcallee = get_ast_child1:p,id:rhs_id;
                or (fcallee != 0 && (get_ast_kind:p,id:fcallee) == AST_IDENT) {
                    ls_bit64 fcp = get_ast_name_ptr:p,id:fcallee;
                    ls_bit64 fcl = get_ast_name_len:p,id:fcallee;
                    ls_bit64 _lalloc = as_lit:"ls_alloc";
                    or (fcl == 8 && (str_eq:fcp,len:8,lit:_lalloc,lit_len:8) == 1) { is_alloc_call = 1; };
                };
            };
            or (fib_f[fi_f] == 1 && is_alloc_call == 1) {
                ls_bit64 _fp1 = as_lit:"柔性数组 '";
                ls_bit64 _fp2 = as_lit:"' 已申领内存，不能再用 ls_alloc 重复申领";
                ErrMsg *fm = make_err_msg:p,prefix_ptr:_fp1,prefix_len:14,name_ptr:fnp_f,name_len:fnl_f,suffix_ptr:_fp2,suffix_len:54;
                ls_bit64 _fl1 = get_ast_line:p,id:id;
                ls_bit64 _fc1 = get_ast_col:p,id:id;
                sema_add_error:s,line:_fl1,col:_fc1,msg_ptr:(fm.ptr),msg_len:(fm.len);
            };
            ls_bit64 fif2 = flex_set_bound:s,name_ptr:fnp_f,name_len:fnl_f,is_bound:1;
        };
    };
    // ★ 下标赋值 a[i]=v → 隐式绑定（不报错）
    or ((get_ast_kind:p,id:lhs_id) == AST_ARRAY_SUBSCRIPT) {
        ls_bit64 fbase_id = get_ast_child1:p,id:lhs_id;
        or (fbase_id != 0 && (get_ast_kind:p,id:fbase_id) == AST_IDENT) {
            ls_bit64 fbp = get_ast_name_ptr:p,id:fbase_id;
            ls_bit64 fbl = get_ast_name_len:p,id:fbase_id;
            ls_bit64 fbi = flex_find:s,name_ptr:fbp,name_len:fbl;
            or (fbi != 0 - 1) {
                ls_bit64 fbset = flex_set_bound:s,name_ptr:fbp,name_len:fbl,is_bound:1;
            };
        };
    };

    or ((get_ast_kind:p,id:lhs_id) == AST_IDENT) {
        ls_bit64 name_ptr = get_ast_name_ptr:p,id:lhs_id;
        ls_bit64_size name_len = get_ast_name_len:p,id:lhs_id;
        SymTab *tab = s.st;
        ls_bit64_symbol j = symtab_lookup:tab,name_ptr:name_ptr,name_len:name_len;
        or (j < tab.n_syms) {
            ls_bit64 sk[] = tab.sym_kind;

            // const
            or (sk[j] == SYM_CONST) {
                ls_bit64 _hv204 = as_lit:"不能修改 const '";
                ls_bit64 _hv205 = as_lit:"'（const 声明的变量、数组、指针一律不可改）";
                ls_bit64 _hv453 = as_lit:"不能修改 const '";
                ls_bit64 _hv366 = ls_strlen:_hv453;
                ls_bit64 _hv454 = as_lit:"'（const 声明的变量、数组、指针一律不可改）";
                ls_bit64 _hv368 = ls_strlen:_hv454;
                ErrMsg *msg = make_err_msg:p,prefix_ptr:_hv204,prefix_len:_hv366,name_ptr:name_ptr,name_len:name_len,suffix_ptr:_hv205,suffix_len:_hv368;
                ls_bit64 _hv463 = get_ast_line:p,id:id;
                ls_bit64 _hv464 = get_ast_col:p,id:id;
                sema_add_error:s,line:_hv463,col:_hv464,msg_ptr:(msg.ptr),msg_len:(msg.len);
            };

            // 参数写保护
            or (sk[j] == SYM_PARAM) {
                ls_bit64 stn[] = tab.sym_type_node;
                ls_bit64 tnode = stn[j];
                ls_bit64 is_ptr = 0;
                ls_bit64 is_struct = 0;
                or (tnode != 0 && (get_ast_kind:p,id:tnode) == AST_TYPE) {
                    ls_bit64 flags = get_ast_flags:p,id:tnode;
                    or ((flags & AST_FLAG_TYPE_PTR_DEPTH_MASK) > 0) { is_ptr = 1; };   /* bit 0-3 = ptr_depth */
                    TypeStr *ts = type_from_ast:p,st:tab,type_node:tnode;
                    is_struct = ts.is_struct;
                };
                or (is_ptr == 0 && is_struct == 0) {
                    // 不能给形参 'a' 赋值（T 不是指针，形参只能读；需要可写请改成指针形参 T *a）
                    ls_bit64 tptr = get_ast_name_ptr:p,id:tnode;
                    ls_bit64 tlen = get_ast_name_len:p,id:tnode;
                    ls_bit64 _hv455 = as_lit:"不能给形参 '";
                    ls_bit64 _hv456 = as_lit:"' 赋值（";
                    ls_bit64 _hv457 = as_lit:" 不是指针，形参只能读；需要可写请改成指针形参 ";
                    ls_bit64 _hv458 = as_lit:"）";
                    ls_bit64_size pre_len = ls_strlen:_hv455;
                    ls_bit64_size mid_len = ls_strlen:_hv456;
                    ls_bit64_size mid2_len = ls_strlen:_hv457;
                    ls_bit64_size star_len = 2;   /* " *" */
                    ls_bit64_size suf_len = ls_strlen:_hv458;
                    ls_bit64 total = pre_len + name_len + mid_len + tlen + mid2_len + tlen + star_len + name_len + suf_len;
                    ls_mem *buf = ls_alloc:(total + 1);
                    ls_bit64 bp = buf;
                    // ★ 用逐段推进的偏移变量（避免长链 bp+a+b+c 在自举 codegen 下被误编译）
                    ls_bit64 off = 0;
                    put_str:(bp + off),src:"不能给形参 '",n:pre_len;
                    off = off + pre_len;
                    ls_memcpy:(bp + off),src:name_ptr,n:name_len;
                    off = off + name_len;
                    put_str:(bp + off),src:"' 赋值（",n:mid_len;
                    off = off + mid_len;
                    ls_memcpy:(bp + off),src:tptr,n:tlen;
                    off = off + tlen;
                    put_str:(bp + off),src:" 不是指针，形参只能读；需要可写请改成指针形参 ",n:mid2_len;
                    off = off + mid2_len;
                    ls_memcpy:(bp + off),src:tptr,n:tlen;
                    off = off + tlen;
                    put_str:(bp + off),src:" *",n:star_len;
                    off = off + star_len;
                    ls_memcpy:(bp + off),src:name_ptr,n:name_len;
                    off = off + name_len;
                    put_str:(bp + off),src:"）",n:suf_len;
                    ls_bit64 _hv465 = get_ast_line:p,id:id;
                    ls_bit64 _hv466 = get_ast_col:p,id:id;
                    sema_add_error:s,line:_hv465,col:_hv466,msg_ptr:bp,msg_len:total;
                };
            };
        };
    };

    // 纯 = 做类型匹配
    or (op == AST_OP_ASSIGN) {
        TypeStr *lt = check_expr:s,p:p,id:lhs_id;
        TypeStr *rt = check_expr:s,p:p,id:rhs_id;
        ls_bit64 ltv = lt;
        ls_bit64 rtv = rt;
        or (ltv != 0 && rtv != 0 && (type_compat:lt,b:rt) != 1) {
            ls_bit64 pre_len2 = 25;
            ls_bit64 mid_len2 = 3;
            ls_bit64 total2 = pre_len2 + lt.len + mid_len2 + rt.len;
            ls_mem *buf2 = ls_alloc:(total2 + 1);
            ls_bit64 bp2 = buf2;
            put_str:bp2,src:"赋值类型不匹配： ",n:pre_len2;
            ls_memcpy:(bp2 + pre_len2),src:lt.ptr,n:lt.len;
            put_str:(bp2 + pre_len2 + lt.len),src:" = ",n:mid_len2;
            ls_memcpy:(bp2 + pre_len2 + lt.len + mid_len2),src:rt.ptr,n:rt.len;
            ls_bit64 _hv467 = get_ast_line:p,id:id;
            ls_bit64 _hv468 = get_ast_col:p,id:id;
            sema_add_error:s,line:_hv467,col:_hv468,msg_ptr:bp2,msg_len:total2;
        };
    };

    return 0;
}


// ============================================================
// S3.3: 常量折叠求值
// 返回 1 = 成功求值，*out_val 有值；0 = 无法求值（有变量）
// ============================================================
ls_bit64 eval_const_expr:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id,ctx:(EvalCtx*)ctx,out_val:(ls_bit64*)out_val{
    or (id == 0) { return 0; };
    ls_bit64 k = get_ast_kind:p,id:id;

    or (k == AST_INT_LIT) {
        out_val[0] = get_ast_int:p,id:id;
        return 1;
    }

    or (k == AST_IDENT) {
        ls_bit64 name_ptr = get_ast_name_ptr:p,id:id;
        ls_bit64_size name_len = get_ast_name_len:p,id:id;
        ls_bit64 pnames[] = ctx.param_names;
        ls_bit64 plens[]  = ctx.param_name_lens;
        ls_bit64 pvals[]  = ctx.param_const_vals;
        ls_bit64 np = ctx.n_params;
        ls_bit64 i = 0;
        loop (; i < np ; i = i + 1 ;0;) {
            or (plens[i] == name_len) {
                or ((str_eq:(pnames[i]),len:name_len,lit:name_ptr,lit_len:name_len) == 1) {
                    out_val[0] = pvals[i];
                    return 1;
                };
            };
        };

        return 0;
    }

    or (k == AST_UNARY) {
        ls_bit64 operand_id = get_ast_child1:p,id:id;
        ls_bit64 op = get_ast_op:p,id:id;
        ls_bit64 v = 0;
        /* ++/-- 不是常量表达式（带副作用），显式放弃折叠 */
        or (op == AST_OP_PRE_INC || op == AST_OP_PRE_DEC || op == AST_OP_POST_INC || op == AST_OP_POST_DEC) {
            return 0;
        };
        or ((eval_const_expr:s,p:p,id:operand_id,ctx:ctx,out_val:(&v)) != 1) {
            return 0;
        };
        or (op == AST_OP_NEG)  { out_val[0] = -v; return 1; };
        or (op == AST_OP_NOT) { out_val[0] = ~v; return 1; };
        or (op == AST_OP_LNOT) {
            or (v == 0) { out_val[0] = 1; };
            or (v != 0) { out_val[0] = 0; };
            return 1;
        };
        return 0;
    }

    or (k == AST_BINARY) {
        ls_bit64 lhs_id = get_ast_child1:p,id:id;
        ls_bit64 rhs_id = get_ast_child2:p,id:id;
        ls_bit64 op2 = get_ast_op:p,id:id;
        ls_bit64 l = 0;
        ls_bit64 r = 0;
        or ((eval_const_expr:s,p:p,id:lhs_id,ctx:ctx,out_val:(&l)) != 1) { return 0; };
        or ((eval_const_expr:s,p:p,id:rhs_id,ctx:ctx,out_val:(&r)) != 1) { return 0; };
        or (op2 == AST_OP_ADD)  { out_val[0] = l + r; return 1; };
        or (op2 == AST_OP_SUB)  { out_val[0] = l - r; return 1; };
        or (op2 == AST_OP_MUL)  { out_val[0] = l * r; return 1; };
        or (op2 == AST_OP_DIV)  { or (r == 0) { return 0; }; out_val[0] = l / r; return 1; };
        or (op2 == AST_OP_MOD)  { or (r == 0) { return 0; }; out_val[0] = l % r; return 1; };
        or (op2 == AST_OP_AND)  { out_val[0] = l & r; return 1; };
        or (op2 == AST_OP_OR)  { out_val[0] = l | r; return 1; };
        or (op2 == AST_OP_XOR)  { out_val[0] = l ^ r; return 1; };
        or (op2 == AST_OP_SHL) { out_val[0] = l << r; return 1; };
        or (op2 == AST_OP_SHR) { out_val[0] = l >> r; return 1; };
        or (op2 == AST_OP_LAND) { or (l != 0 && r != 0) { out_val[0] = 1; } or (l == 0 || r == 0) { out_val[0] = 0; }; return 1; };
        or (op2 == AST_OP_LOR) { or (l != 0 || r != 0) { out_val[0] = 1; } or (l == 0 && r == 0) { out_val[0] = 0; }; return 1; };
        or (op2 == AST_OP_EQ) { or (l == r) { out_val[0] = 1; } or (l != r) { out_val[0] = 0; }; return 1; };
        or (op2 == AST_OP_NE) { or (l != r) { out_val[0] = 1; } or (l == r) { out_val[0] = 0; }; return 1; };
        or (op2 == AST_OP_LT) { or (l < r)  { out_val[0] = 1; } or (l >= r) { out_val[0] = 0; }; return 1; };
        or (op2 == AST_OP_GT) { or (l > r)  { out_val[0] = 1; } or (l <= r) { out_val[0] = 0; }; return 1; };
        or (op2 == AST_OP_LE) { or (l <= r) { out_val[0] = 1; } or (l > r)  { out_val[0] = 0; }; return 1; };
        or (op2 == AST_OP_GE) { or (l >= r) { out_val[0] = 1; } or (l < r)  { out_val[0] = 0; }; return 1; };
        return 0;
    }
    or (1){return 0;};
    
}


// ============================================================
// S3.3: check_call —— 函数调用检查 + 契约常量折叠
// ============================================================
// v3.0：谓词形态 A 判定（六种比较）
ls_bit64 contract_cmp_op:(ls_bit64)op{
    or (op == AST_OP_EQ) { return 1; }
    or (op == AST_OP_NE) { return 1; }
    or (op == AST_OP_LT) { return 1; }
    or (op == AST_OP_GT) { return 1; }
    or (op == AST_OP_LE) { return 1; }
    or (op == AST_OP_GE) { return 1; }
    or (1){return 0;};
}


// v3.0：形态 B 判定 —— cond 是否为「返回 ls_bool 且恰一实参」的函数调用
//   合法时把传参节点写入 out_val[0]
ls_bit64 contract_pred_call:(Sema*)s,p:(Parser*)p,cond:(ls_bit64)cond,out_val:(ls_bit64*)out_val{
    or ((get_ast_kind:p,id:cond) != AST_CALL) { return 0; };
    ls_bit64 callee = get_ast_child1:p,id:cond;
    or ((get_ast_kind:p,id:callee) != AST_IDENT) { return 0; };

    ls_bit64 np = get_ast_name_ptr:p,id:callee;
    ls_bit64 nl = get_ast_name_len:p,id:callee;
    SymTab *tab = s.st;
    ls_bit64_symbol j = symtab_lookup:tab,name_ptr:np,name_len:nl;
    or (!(j < tab.n_syms)) { return 0; };

    ls_bit64 sk[] = tab.sym_kind;
    or (sk[j] != SYM_FUNC) { return 0; };

    ls_bit64 sn[] = tab.sym_node;
    ls_bit64 fn_node = sn[j];
    or (!(fn_node != 0 && (get_ast_kind:p,id:fn_node) == AST_FUNC_DECL)) { return 0; };

    // 返回类型必须 ls_bool
    ls_bit64 rt = get_ast_child3:p,id:fn_node;
    or (!(rt != 0 && (get_ast_kind:p,id:rt) == AST_TYPE)) { return 0; };
    ls_bit64 rp = get_ast_name_ptr:p,id:rt;
    ls_bit64 rl = get_ast_name_len:p,id:rt;
    ls_bit64 _hv206 = as_lit:"ls_bool";
    or ((str_eq:rp,len:rl,lit:_hv206,lit_len:7) != 1) { return 0; };

    // 实参必须恰一个
    ls_bit64 n_args = ast_child_count:p,id:cond;
    or (n_args != 1) { return 0; };

    out_val[0] = ast_child:p,id:cond,i:0;
    return 1;
}


// v3.0：@fun(cond) 调用点契约检查
TypeStr * check_call_contract_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id{
    ls_bit64 callee = get_ast_child1:p,id:id;
    or ((get_ast_kind:p,id:callee) != AST_IDENT) {
        ls_bit64 _hv63 = get_ast_line:p,id:id;
        ls_bit64 _hv64 = get_ast_col:p,id:id;
        ls_bit64 _hv207 = as_lit:"@ 后必须是函数名";
        sema_add_error:s,line:_hv63,col:_hv64,msg_ptr:_hv207,msg_len:23;
        ls_bit64 _hv376 = cs_ty_ls_bit64:;
        return make_type_str:_hv376,len:8,depth:0,is_float:0,is_struct:0;
    };
    ls_bit64 fname_ptr = get_ast_name_ptr:p,id:callee;
    ls_bit64_size fname_len = get_ast_name_len:p,id:callee;

    // 步骤 1：函数必须存在
    SymTab *tab = s.st;
    ls_bit64_symbol j = symtab_lookup:tab,name_ptr:fname_ptr,name_len:fname_len;
    or (j >= tab.n_syms) {
        ls_bit64 _hv208 = as_lit:"未定义的函数 '";
        ls_bit64 _hv209 = as_lit:"'";
        ErrMsg *em = make_err_msg:p,prefix_ptr:_hv208,prefix_len:20,name_ptr:fname_ptr,name_len:fname_len,suffix_ptr:_hv209,suffix_len:1;
        ls_bit64 _hv469 = get_ast_line:p,id:id;
        ls_bit64 _hv470 = get_ast_col:p,id:id;
        sema_add_error:s,line:_hv469,col:_hv470,msg_ptr:(em.ptr),msg_len:(em.len);
        ls_bit64 _hv377 = cs_ty_ls_bit64:;
        return make_type_str:_hv377,len:8,depth:0,is_float:0,is_struct:0;
    };
    ls_bit64 sk[] = tab.sym_kind;
    ls_bit64 _hv443 = cs_ty_ls_bit64:;
    or (sk[j] != SYM_FUNC) { return make_type_str:_hv443,len:8,depth:0,is_float:0,is_struct:0; };

    // 步骤 2/3/4：逐传参
    ls_bit64 args_blk = get_ast_child2:p,id:id;
    ls_bit64 _hv444 = cs_ty_ls_bit64:;
    or (args_blk == 0) { return make_type_str:_hv444,len:8,depth:0,is_float:0,is_struct:0; };
    ls_bit64 n_args = get_ast_int:p,id:id;
    ls_bit64 ai = 0;
    loop (; ai < n_args ; ai = ai + 1 ;0;) {
        ls_bit64 arg = ast_child:p,id:args_blk,i:ai;
        or (arg != 0) {
            // 步骤 3：符号检查（所有传参都做）
            check_expr_s31:s,p:p,id:arg;

            ls_bit64 has_expr = arg_has_expr:p,arg_id:arg;
            or (has_expr == 1) {
                // 步骤 2：形态校验（只对有表达式的传参）
                //   形态 A：最外层二元比较（传参 = 左操作数）
                //   形态 B：单实参 ls_bool 返回函数调用（传参 = 唯一实参）
                ls_bit64 ak = get_ast_kind:p,id:arg;
                ls_bit64 is_cmp = 0;
                ls_bit64 _cop = get_ast_op:p,id:arg;
                or (ak == AST_BINARY) { is_cmp = contract_cmp_op:_cop; };
                ls_bit64 *pred_arg = ls_alloc:8;
                ls_bit64 is_pred = 0;
                or (ak == AST_CALL) { is_pred = contract_pred_call:s,p:p,cond:arg,out_val:pred_arg; };
                ls_bit64 form_ok = is_cmp + is_pred;
                or (form_ok == 0) {
                    ls_bit64 _hv65 = get_ast_line:p,id:arg;
                    ls_bit64 _hv66 = get_ast_col:p,id:arg;
                    ls_bit64 _hv210 = as_lit:"函数协议的传参表达式形态不合法：只允许单一比较或布尔返回函数调用";
                    ls_bit64 _hv211 = as_lit:"正确写法 @funA:(x != 0),b；复合条件请拆成单一判断";
                    sema_add_error_ex:s,line:_hv65,col:_hv66,msg_ptr:_hv210,msg_len:96,hint_ptr:_hv211,hint_len:65;
                };
                or (form_ok != 0) {
                    // 步骤 4：编译期常量裁决（仅形态 A 可折叠）
                    or (is_cmp == 1) {
                        EvalCtx *ctxbuf = ls_alloc:64;
                        ls_bit64 *vbuf = ls_alloc:8;
                        ls_bit64 folded = eval_const_expr:s,p:p,id:arg,ctx:ctxbuf,out_val:vbuf;
                        or (folded == 1) {
                            // vv 直接用 vbuf
                            or (vbuf[0] == 0) {
                                ls_bit64 _hv212 = as_lit:"函数协议违反：调用 '";
                                ls_bit64 _hv213 = as_lit:"' 时传参条件编译期求值为假";
                                ErrMsg *em2 = make_err_msg:p,prefix_ptr:_hv212,prefix_len:29,name_ptr:fname_ptr,name_len:fname_len,suffix_ptr:_hv213,suffix_len:38;
                                ls_bit64 _hv471 = get_ast_line:p,id:arg;
                                ls_bit64 _hv472 = get_ast_col:p,id:arg;
                                sema_add_error:s,line:_hv471,col:_hv472,msg_ptr:(em2.ptr),msg_len:(em2.len);
                            };
                        };
                    };
                };
            };
        };
    };


    ls_bit64 _hv380 = cs_ty_ls_bit64:;
    return make_type_str:_hv380,len:8,depth:0,is_float:0,is_struct:0;
}


// 实参 (ls_mem*)强转 → 放行(返回1)
ls_bool mem_arg_cast_ok:(Parser*)p,arg_id:(ls_bit64)arg_id{
    ls_bit64 ct = get_ast_child1:p,id:arg_id;
    or (ct == 0) { return LS_FALSE; };
    or ((get_ast_kind:p,id:ct) != AST_TYPE) { return LS_FALSE; };
    ls_bit64 cnp = get_ast_name_ptr:p,id:ct;
    ls_bit64 cnl = get_ast_name_len:p,id:ct;
    ls_bit64 _hv214 = as_lit:"ls_mem";
    or (cnp != 0 && cnl == 6 && (str_eq:cnp,len:6,lit:_hv214,lit_len:6) == 1) { return LS_TRUE; };
    return LS_FALSE;
}

// 实参是返回 ls_mem* 的调用 → 放行(返回1)
ls_bool mem_arg_call_ok:(Sema*)s,p:(Parser*)p,arg_id:(ls_bit64)arg_id{
    ls_bit64 ci = get_ast_child1:p,id:arg_id;
    or (ci == 0) { return LS_FALSE; };
    or ((get_ast_kind:p,id:ci) != AST_IDENT) { return LS_FALSE; };
    ls_bit64 cnp2 = get_ast_name_ptr:p,id:ci;
    ls_bit64 cnl2 = get_ast_name_len:p,id:ci;
    SymTab *ctab = s.st;
    ls_bit64_symbol cj = symtab_lookup:ctab,name_ptr:cnp2,name_len:cnl2;
    or (cj >= ctab.n_syms) { return LS_FALSE; };
    ls_bit64 cn[] = ctab.sym_node;
    ls_bit64 cfnode = cn[cj];
    or (cfnode == 0) { return LS_FALSE; };
    or ((get_ast_kind:p,id:cfnode) != AST_FUNC_DECL) { return LS_FALSE; };
    ls_bit64 crt = get_ast_child3:p,id:cfnode;
    or (crt == 0) { return LS_FALSE; };
    or ((get_ast_kind:p,id:crt) != AST_TYPE) { return LS_FALSE; };
    ls_bit64 rnp = get_ast_name_ptr:p,id:crt;
    ls_bit64 rnl = get_ast_name_len:p,id:crt;
    ls_bit64 rflags = get_ast_flags:p,id:crt;
    ls_bit64 rdepth = (rflags & AST_FLAG_TYPE_PTR_DEPTH_MASK);
    ls_bit64 _hv215 = as_lit:"ls_mem";
    or (rnp != 0 && rnl == 6 && (str_eq:rnp,len:6,lit:_hv215,lit_len:6) == 1 && rdepth > 0) { return LS_TRUE; };
    return LS_FALSE;
}

// ★ 2026-12-02（对齐 C check_mem_param_arg）：形参类型是 ls_mem*（具名、depth>0）时，
//   实参必须是 ls_mem* / 空指针 0 / 字符串字面量 / (ls_mem*)强转 / 返回 ls_mem* 的调用，
//   否则报错（不能靠实参反推形参类型）。返回 1 = 已报错。


ls_bit64 mem_param_arg_check:(Sema*)s,p:(Parser*)p,param_ts:(TypeStr*)param_ts,arg_id:(ls_bit64)arg_id,arg_ts:(TypeStr*)arg_ts,idx:(ls_bit64)idx,fname_ptr:(ls_bit64)fname_ptr,fname_len:(ls_bit64)fname_len{
    // 形参必须是 ls_mem 且指针
    or (param_ts.len != 6) { return 0; };
    ls_bit64 _hv216 = as_lit:"ls_mem";
    or ((str_eq:(param_ts.ptr),len:6,lit:_hv216,lit_len:6) == 0) { return 0; };
    or (param_ts.depth == 0) { return 0; };
    // 实参已是 ls_mem* → 放行
    ls_bit64 _hv217 = as_lit:"ls_mem";
    or (arg_ts.len == 6 && (str_eq:(arg_ts.ptr),len:6,lit:_hv217,lit_len:6) == 1 && arg_ts.depth > 0) { return 0; };
    // 实参是 0 空指针 / 字符串字面量 / (ls_mem*)强转 / 返回 ls_mem* 的调用 → 放行
    ls_bit64 ak = get_ast_kind:p,id:arg_id;
    or (ak == AST_INT_LIT) { return 0; };
    or (ak == AST_STRING_LIT) { return 0; };
    // 实参是 (ls_mem*)强转 → 放行
    or (ak == AST_CAST) {
        return mem_arg_cast_ok:p,arg_id:arg_id;
    };
    // 实参是返回 ls_mem* 的调用 → 放行
    or (ak == AST_CALL) {
        return mem_arg_call_ok:s,p:p,arg_id:arg_id;
    };
    // 报错：argument %d of '%s' type mismatch: expected ls_mem*, got <arg>（形参是 ls_mem*...）
    ls_mem *fb = ls_alloc:1024;
    ls_bit64 fp = fb;
    ls_bit64 off = 0;
    put_str:(fp + off),src:"argument ",n:9; off = off + 9;
    ls_bit64 _wl = sw_int_to_dec:(fp + off),cap:32,v:idx; off = off + _wl;
    put_str:(fp + off),src:" of '",n:5; off = off + 5;
    ls_memcpy:(fp + off),src:fname_ptr,n:fname_len; off = off + fname_len;
    put_str:(fp + off),src:"' type mismatch: expected ls_mem*, got ",n:39; off = off + 39;
    ls_memcpy:(fp + off),src:arg_ts.ptr,n:arg_ts.len; off = off + arg_ts.len;
    ls_bit64 _dp = 0;
    loop (; _dp < arg_ts.depth ; _dp = _dp + 1 ;0;) {
        put_str:(fp + off),src:"*",n:1; off = off + 1;
    };
    put_str:(fp + off),src:" （形参是 ls_mem*，实参必须是 ls_mem*；要确定具体类型，请在函数体内写 `具体类型 *p = 实参;`，不能靠实参反推形参类型）",n:162;
    off = off + 162;
    ls_bit64 _hv67 = get_ast_line:p,id:arg_id;
    ls_bit64 _hv68 = get_ast_col:p,id:arg_id;
    sema_add_error:s,line:_hv67,col:_hv68,msg_ptr:fp,msg_len:off;
    return 1;
}

// ★ 2026-12-17（对齐 C 版 is_integer_type_name）：整数类型名判定（指针不算）
ls_bit64 ts_is_integer:(TypeStr*)t{
    or (t == 0) { return 0; };
    or (t.depth > 0) { return 0; };
    ls_bit64 _il1 = as_lit:"ls_int_lit";
    or (t.len == 10 && (str_eq:(t.ptr),len:10,lit:_il1,lit_len:10) == 1) { return 1; };
    ls_bit64 _il2 = as_lit:"ls_bool";
    or (t.len == 7 && (str_eq:(t.ptr),len:7,lit:_il2,lit_len:7) == 1) { return 1; };
    ls_bit64 _il3 = as_lit:"ls_uint64";
    or (t.len == 9 && (str_eq:(t.ptr),len:9,lit:_il3,lit_len:9) == 1) { return 1; };
    // 浮点排除
    ls_bit64 _il4 = as_lit:"ls_bit1_bit8_bit23";
    or (t.len == 18 && (str_eq:(t.ptr),len:18,lit:_il4,lit_len:18) == 1) { return 0; };
    ls_bit64 _il5 = as_lit:"ls_bit1_bit11_bit52";
    or (t.len == 19 && (str_eq:(t.ptr),len:19,lit:_il5,lit_len:19) == 1) { return 0; };
    ls_bit64 _il6 = as_lit:"ls_bit64_bit64";
    or (t.len == 14 && (str_eq:(t.ptr),len:14,lit:_il6,lit_len:14) == 1) { return 0; };
    // 整数命名族
    ls_bit64 _ilp = as_lit:"ls_bit8";
    or (t.len >= 7 && (str_eq:(t.ptr),len:7,lit:_ilp,lit_len:7) == 1) { return 1; };
    ls_bit64 _ilp16 = as_lit:"ls_bit16";
    or (t.len >= 8 && (str_eq:(t.ptr),len:8,lit:_ilp16,lit_len:8) == 1) { return 1; };
    ls_bit64 _ilp32 = as_lit:"ls_bit32";
    or (t.len >= 8 && (str_eq:(t.ptr),len:8,lit:_ilp32,lit_len:8) == 1) { return 1; };
    ls_bit64 _ilp64 = as_lit:"ls_bit64";
    or (t.len >= 8 && (str_eq:(t.ptr),len:8,lit:_ilp64,lit_len:8) == 1) { return 1; };
    return 0;
}

// ★ 2026-12-17（对齐 C 版 type 名：base + depth 个 '*'）：写入 out，返回长度
ls_bit64 ts_write_named:(TypeStr*)t,out:(ls_bit64)out,cap:(ls_bit64)cap{
    or (t == 0) {
        put_str:out,src:"?",n:1;
        return 1;
    };
    ls_bit64 off = 0;
    or (t.len > 0 && off + t.len < cap) {
        ls_memcpy:(out + off),src:(t.ptr),n:(t.len);
        off = off + t.len;
    };
    ls_bit64 k = 0;
    loop (; k < t.depth && off + 1 < cap ; k = k + 1 ;0;) {
        put_str:(out + off),src:"*",n:1;
        off = off + 1;
    };
    return off;
}

// ★ 2026-12-17（对齐 C 版实参规则 3.5/3.6/3.7）：
//   3.5 形参 T（整型）  收到 "字符串" → 报错
//   3.6 形参 T（整型）  收到 T*       → 报错
//   3.7 形参 T*         收到整数      → 报错
//   返回 1 = 已报错
ls_bit64 arg_kind_check:(Sema*)s,p:(Parser*)p,param_ts:(TypeStr*)param_ts,arg_id:(ls_bit64)arg_id,arg_ts:(TypeStr*)arg_ts,idx:(ls_bit64)idx,fname_ptr:(ls_bit64)fname_ptr,fname_len:(ls_bit64)fname_len,arg_is_array:(ls_bit64)arg_is_array{
    or (param_ts == 0) { return 0; };
    or (arg_ts == 0) { return 0; };
    ls_bit64 p_ptr = 0;
    or (param_ts.depth > 0) { p_ptr = 1; };
    ls_bit64 a_ptr = 0;
    or (arg_ts.depth > 0) { a_ptr = 1; };
    ls_bit64 ak = get_ast_kind:p,id:arg_id;
    // 字符串字面量按指针算（C 里是 char*）
    or (ak == AST_STRING_LIT) { a_ptr = 1; };
    ls_bit64 p_int = 0;
    or (p_ptr == 0 && (ts_is_integer:param_ts) == 1) { p_int = 1; };
    ls_bit64 p_mem_ptr = 0;
    ls_bit64 _mk = as_lit:"ls_mem";
    or (param_ts.len == 6 && (str_eq:(param_ts.ptr),len:6,lit:_mk,lit_len:6) == 1 && param_ts.depth > 0) { p_mem_ptr = 1; };

    ls_bit64 _p1 = as_lit:"第 ";
    ls_bit64 _p2 = as_lit:" 个参数不能传字符串：";
    ls_bit64 _p3 = as_lit:" 需要 ";
    ls_bit64 _q1 = as_lit:"第 ";
    ls_bit64 _q2 = as_lit:" 个参数类型不匹配：需要 ";
    ls_bit64 _q3 = as_lit:"，传入 ";

    // 3.4 兜底：形参 ls_mem* 且实参是字符串字面量
    or (p_mem_ptr == 1 && ak == AST_STRING_LIT) {
        ls_mem *buf = ls_alloc:1024;
        ls_bit64 bp = buf;
        ls_bit64 off = 0;
        put_str:(bp + off),src:"第 ",n:4; off = off + 4;
        ls_bit64 wl = sw_int_to_dec:(bp + off),cap:32,v:(idx + 1); off = off + wl;
        put_str:(bp + off),src:" 个参数不能传字符串：",n:31; off = off + 31;
        ls_memcpy:(bp + off),src:fname_ptr,n:fname_len; off = off + fname_len;
        put_str:(bp + off),src:" 需要 ",n:8; off = off + 8;
        ls_bit64 pl1 = ts_write_named:param_ts,out:(bp + off),cap:64; off = off + pl1;
        ls_bit64 ln1 = get_ast_line:p,id:arg_id;
        ls_bit64 cn1 = get_ast_col:p,id:arg_id;
        sema_add_error:s,line:ln1,col:cn1,msg_ptr:bp,msg_len:off;
        return 1;
    };

    // 3.5 形参整型 + 实参字符串字面量
    or (p_int == 1 && ak == AST_STRING_LIT) {
        ls_mem *buf2 = ls_alloc:1024;
        ls_bit64 bp2 = buf2;
        ls_bit64 off2 = 0;
        put_str:(bp2 + off2),src:"第 ",n:4; off2 = off2 + 4;
        ls_bit64 wl2 = sw_int_to_dec:(bp2 + off2),cap:32,v:(idx + 1); off2 = off2 + wl2;
        put_str:(bp2 + off2),src:" 个参数不能传字符串：",n:31; off2 = off2 + 31;
        ls_memcpy:(bp2 + off2),src:fname_ptr,n:fname_len; off2 = off2 + fname_len;
        put_str:(bp2 + off2),src:" 需要 ",n:8; off2 = off2 + 8;
        ls_bit64 pl2 = ts_write_named:param_ts,out:(bp2 + off2),cap:64; off2 = off2 + pl2;
        ls_bit64 ln2 = get_ast_line:p,id:arg_id;
        ls_bit64 cn2 = get_ast_col:p,id:arg_id;
        sema_add_error:s,line:ln2,col:cn2,msg_ptr:bp2,msg_len:off2;
        return 1;
    };

    // 3.6 形参整型 + 实参指针
    or (p_int == 1 && a_ptr == 1) {
        ls_mem *buf3 = ls_alloc:1024;
        ls_bit64 bp3 = buf3;
        ls_bit64 off3 = 0;
        put_str:(bp3 + off3),src:"第 ",n:4; off3 = off3 + 4;
        ls_bit64 wl3 = sw_int_to_dec:(bp3 + off3),cap:32,v:(idx + 1); off3 = off3 + wl3;
        put_str:(bp3 + off3),src:" 个参数类型不匹配：需要 ",n:35; off3 = off3 + 35;
        ls_bit64 pl3 = ts_write_named:param_ts,out:(bp3 + off3),cap:64; off3 = off3 + pl3;
        put_str:(bp3 + off3),src:"，传入 ",n:10; off3 = off3 + 10;
        ls_bit64 al3 = ts_write_named:arg_ts,out:(bp3 + off3),cap:64; off3 = off3 + al3;
        // 字符串字面量：C 版 arg_type 也是 "ls_bit64"（sema 历史包袱），这里同样按 arg_ts 打
        ls_bit64 ln3 = get_ast_line:p,id:arg_id;
        ls_bit64 cn3 = get_ast_col:p,id:arg_id;
        sema_add_error:s,line:ln3,col:cn3,msg_ptr:bp3,msg_len:off3;
        return 1;
    };

    // 3.7 形参指针 + 实参整数（非 0 字面量，非数组名）
    or (p_ptr == 1 && a_ptr == 0 && (ts_is_integer:arg_ts) == 1 && ak != AST_INT_LIT && arg_is_array == 0) {
        ls_mem *buf4 = ls_alloc:1024;
        ls_bit64 bp4 = buf4;
        ls_bit64 off4 = 0;
        put_str:(bp4 + off4),src:"第 ",n:4; off4 = off4 + 4;
        ls_bit64 wl4 = sw_int_to_dec:(bp4 + off4),cap:32,v:(idx + 1); off4 = off4 + wl4;
        put_str:(bp4 + off4),src:" 个参数类型不匹配：需要 ",n:35; off4 = off4 + 35;
        ls_bit64 pl4 = ts_write_named:param_ts,out:(bp4 + off4),cap:64; off4 = off4 + pl4;
        put_str:(bp4 + off4),src:"，传入 ",n:10; off4 = off4 + 10;
        ls_bit64 al4 = ts_write_named:arg_ts,out:(bp4 + off4),cap:64; off4 = off4 + al4;
        ls_bit64 ln4 = get_ast_line:p,id:arg_id;
        ls_bit64 cn4 = get_ast_col:p,id:arg_id;
        sema_add_error:s,line:ln4,col:cn4,msg_ptr:bp4,msg_len:off4;
        return 1;
    };
    return 0;
}

ls_bit64 check_call_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id{
    ls_bit64 callee_id = get_ast_child1:p,id:id;
    or ((get_ast_kind:p,id:callee_id) != AST_IDENT) {   // 必须是 IDENT
        return 0;
    };
    ls_bit64 fname_ptr = get_ast_name_ptr:p,id:callee_id;
    ls_bit64_size fname_len = get_ast_name_len:p,id:callee_id;
    ls_bit64 _hv218 = as_lit:"ls_printf";
    or ((str_eq:fname_ptr,len:fname_len,lit:_hv218,lit_len:9) == 1) {
        return 0;
    };
    // 查 FUNC 符号
    SymTab *tab = s.st;
    ls_bit64_symbol j = symtab_lookup:tab,name_ptr:fname_ptr,name_len:fname_len;
    or (j >= tab.n_syms) {
        // 未定义函数
        // 消息：undefined function 'xxx'
        ls_bit64 _hv219 = as_lit:"未定义的函数 '";
        ls_bit64 _hv220 = as_lit:"'";
        ErrMsg *msg = make_err_msg:p,prefix_ptr:_hv219,prefix_len:20,name_ptr:fname_ptr,name_len:fname_len,suffix_ptr:_hv220,suffix_len:1;
        ls_bit64 _hv473 = get_ast_line:p,id:id;
        ls_bit64 _hv474 = get_ast_col:p,id:id;
        sema_add_error:s,line:_hv473,col:_hv474,msg_ptr:(msg.ptr),msg_len:(msg.len);
        return 0;
    };

    ls_bit64 sk[] = tab.sym_kind;
    or (sk[j] != SYM_FUNC) {
        // 简化：不报错（C 版会报 undefined function 或类型错）
        return 0;
    };

    // ★ 2026-12-13（方案C）：可见性——调用别的模块的私有函数 → 视同未定义。
    //   vis==1（open/extern/主模块自有）或定义模块==当前模块 才允许。
    ls_bit64 smd[] = tab.sym_module;
    ls_bit64 svs[] = tab.sym_vis;
    or (svs[j] == 0 && smd[j] != tab.cur_module) {
        ls_bit64 _hv219v = as_lit:"未定义的函数 '";
        ls_bit64 _hv220v = as_lit:"'";
        ErrMsg *msgv = make_err_msg:p,prefix_ptr:_hv219v,prefix_len:20,name_ptr:fname_ptr,name_len:fname_len,suffix_ptr:_hv220v,suffix_len:1;
        ls_bit64 _hv473v = get_ast_line:p,id:id;
        ls_bit64 _hv474v = get_ast_col:p,id:id;
        sema_add_error:s,line:_hv473v,col:_hv474v,msg_ptr:(msgv.ptr),msg_len:(msgv.len);
        return 0;
    };

    // 拿 FUNC AST 节点
    ls_bit64 sn[] = tab.sym_node;
    ls_bit64 fn_node = sn[j];
    or (fn_node == 0) { return 0; };

    // 参数个数
    ls_bit64 n_args = ast_child_count:p,id:id;
    // 被调函数参数个数：优先用符号表里注册时存好的（跨模块安全），
    // 否则退回用本地 AST 数（同模块时两者一致）。
    ls_bit64 cnt_params = 0;
    ls_bit64 spc3[] = tab.sym_param_count;
    or (j < tab.n_syms) {
        cnt_params = spc3[j];
    };


    or (n_args != cnt_params) {
        // 参数个数不匹配
        ls_bit64 _hv69 = get_ast_line:p,id:id;
        ls_bit64 _hv70 = get_ast_col:p,id:id;
        ls_bit64 _hv221 = as_lit:"函数实参个数不匹配";
        sema_add_error:s,line:_hv69,col:_hv70,msg_ptr:_hv221,msg_len:27;
        return 0;
    };

    // S4: 参数类型检查
    // ★ 跨模块守卫：fn_node 来自定义它的 Parser，若 != 当前 p，则 AST id 空间错位，
    //   不能用当前 p 走 ast_child_count/ast_child（会越界崩溃）。
    //   判定：在当前 p 里该节点的名字若与 callee 名不一致（或越界），即跨模块 → 跳过逐参检查
    //   （参数个数已由 sym_param_count 校验，与 C 版行为对齐：C 存真指针无所谓）。
    ls_bit64 n_fn_params = 0;
    or (fn_node < p.ast_count) {
        ls_bit64 fnn_p = get_ast_name_ptr:p,id:fn_node;
        ls_bit64 fnn_l = get_ast_name_len:p,id:fn_node;
        or (fnn_l == fname_len && (str_eq:fnn_p,len:fnn_l,lit:fname_ptr,lit_len:fname_len) == 1) {
            n_fn_params = ast_child_count:p,id:fn_node;
        };
    };
    ls_bit64 ipt = 0;
    ls_bit64 iat = 0;
    loop (; ipt < n_fn_params && iat < n_args ; ipt = ipt + 1 ;0;) {
        ls_bit64 c_2 = ast_child:p,id:fn_node,i:ipt;
        or ((get_ast_kind:p,id:c_2) == AST_PARAM) {
            ls_bit64 ptype_node = get_ast_child1:p,id:c_2;
            TypeStr *param_ts = type_from_ast:p,st:tab,type_node:ptype_node;

            ls_bit64 arg_node = ast_child:p,id:id,i:iat;
            TypeStr *arg_ts = check_expr:s,p:p,id:arg_node;

            ls_bit64 pttv = get_ast_kind:p,id:arg_node;
            ls_bit64 ptv = param_ts;
            ls_bit64 atv = arg_ts;
            // ★ 2026-12-11（阶段2，对齐 C 版 check_call 枚举规则）：
            //   枚举相关传参按底层宽度严格匹配（专项函数 enum_call_arg_check）。
            //   命中枚举时它返回 1（已自行判断并报错），跳过通用 type_compat（否则裸 ls_bit64 万能兼容会放过）。
            ls_bit64 enum_handled = enum_call_arg_check:s,p:p,param_ts:param_ts,arg_node:arg_node;
            or (enum_handled == 0 && ptv != 0 && atv != 0 && (type_compat:param_ts,b:arg_ts) != 1) {
                ls_bit64 _hv71 = get_ast_line:p,id:arg_node;
                ls_bit64 _hv72 = get_ast_col:p,id:arg_node;
                ls_bit64 _hv222 = as_lit:"调用时实参类型不匹配";
                sema_add_error:s,line:_hv71,col:_hv72,msg_ptr:_hv222,msg_len:30;
            };
            or (ptv != 0 && atv != 0) {
                mem_param_arg_check:s,p:p,param_ts:param_ts,arg_id:arg_node,arg_ts:arg_ts,idx:iat,fname_ptr:fname_ptr,fname_len:fname_len;
            };
            // ★ 2026-12-17（对齐 C 版实参规则 3.5/3.6/3.7）：参数类型不匹配 / 不能传字符串
            or (ptv != 0 && atv != 0) {
                ls_bit64 _arg_is_arr = 0;
                or (pttv == AST_IDENT) {
                    ls_bit64 _anp = get_ast_name_ptr:p,id:arg_node;
                    ls_bit64 _anl = get_ast_name_len:p,id:arg_node;
                    ls_bit64_symbol _aj = symtab_lookup:tab,name_ptr:_anp,name_len:_anl;
                    or (_aj < tab.n_syms) {
                        ls_bit64 _sk[] = tab.sym_kind;
                        or (_sk[_aj] == SYM_VAR || _sk[_aj] == SYM_PARAM) {
                            ls_bit64 _stn[] = tab.sym_type_node;
                            ls_bit64 _tn = _stn[_aj];
                            or (_tn != 0) {
                                ls_bit64 _asz = ast_get_array_size:p,id:_tn;
                                ls_bit64 _nfr = get_ast_flags:p,id:_tn;
                                ls_bit64 _ndp = (_nfr & AST_FLAG_TYPE_PTR_DEPTH_MASK);
                                or (_asz != 0 && _ndp == 0) { _arg_is_arr = 1; };
                            };
                        };
                    };
                };
                arg_kind_check:s,p:p,param_ts:param_ts,arg_id:arg_node,arg_ts:arg_ts,idx:iat,fname_ptr:fname_ptr,fname_len:fname_len,arg_is_array:_arg_is_arr;
            };
            iat = iat + 1;
        };
    };


    // 收集实参的常量化信息（改成指针）
    ls_bit64 *arg_vals        = ls_alloc:(64 * 8);
    ls_bit64 *arg_consts      = ls_alloc:(64 * 8);
    ls_bit64 *param_names     = ls_alloc:(64 * 8);
    ls_bit64 *param_name_lens = ls_alloc:(64 * 8);
    ls_bit64 *param_vals      = ls_alloc:(64 * 8);

    ls_bit64 ipa = 0;
    ls_bit64 ia = 0;
    loop (; ipa < n_fn_params && ia < 64 ; ipa = ipa + 1 ;0;) {
        ls_bit64 c_3 = ast_child:p,id:fn_node,i:ipa;
        or ((get_ast_kind:p,id:c_3) == AST_PARAM) {
            ls_bit64 pn_ptr = get_ast_name_ptr:p,id:c_3;
            ls_bit64_size pn_len = get_ast_name_len:p,id:c_3;
            param_names[ia]  = pn_ptr;
            param_name_lens[ia] = pn_len;

            ls_bit64 arg_node_2 = ast_child:p,id:id,i:ia;
            ls_bit64 arg_kind = get_ast_kind:p,id:arg_node_2;
            or (arg_kind == AST_INT_LIT) {
                arg_vals[ia] = 1;
                arg_consts[ia] = get_ast_int:p,id:arg_node_2;
                param_vals[ia] = arg_consts[ia];
            };
            or (arg_kind != AST_INT_LIT) {
                arg_vals[ia] = 0;
                arg_consts[ia] = 0;
                param_vals[ia] = 0;
            };
            ia = ia + 1;
        };
    };

    ls_bit64 n_params_collected = ia;

    // ★ 跨模块守卫：frs/frc/req_* 均按 fn_node（可能来自别的 Parser）索引，跨模块越界。
    //   仅当 fn_node 属于当前 p（本地函数）才做 @guard 常量折叠。
    ls_bit64 fn_is_local = 0;
    or (fn_node < p.ast_count) {
        ls_bit64 lnn_p = get_ast_name_ptr:p,id:fn_node;
        ls_bit64 lnn_l = get_ast_name_len:p,id:fn_node;
        or (lnn_l == fname_len && (str_eq:lnn_p,len:lnn_l,lit:fname_ptr,lit_len:fname_len) == 1) {
            fn_is_local = 1;
        };
    };

    // 对每个 @guard（is_pre=1）做常量折叠
    ls_bit64 start = 0;
    ls_bit64 cnt = 0;
    ls_bit64 *rcp = ls_alloc:8;
    ls_bit64 *rip = ls_alloc:8;
    ls_bit64 *rmp = ls_alloc:8;
    ls_bit64 *rml = ls_alloc:8;
    ls_bit64 *rit = ls_alloc:8;
    or (fn_is_local == 1) {
        ls_bit64 frs[] = p.func_req_start;
        ls_bit64 frc[] = p.func_req_count;
        start = frs[fn_node];
        cnt = frc[fn_node];
        rcp = p.req_cond;
        rip = p.req_is_pre;
        rmp = p.req_msg_ptr;
        rml = p.req_msg_len;
        rit = p.req_is_type_form;
    };

    ls_bit64 gi = 0;
    loop (; gi < cnt ; gi = gi + 1 ;0;) {
        ls_bit64 ri = start + gi;
        /* v2.0：类型声明形态 cond 为 0，跳过常量折叠 */
        or (rit[ri] == 0 && rip[ri] == 1) {
            ls_bit64 all_const = 1;
            ls_bit64 ai2 = 0;
            loop (; ai2 < n_params_collected ; ; ;) {
                or (arg_vals[ai2] == 0) { all_const = 0; };
                ai2 = ai2 + 1;
            };

            or (all_const == 1) {
                // 构造 EvalCtx
                EvalCtx *ectx = ls_alloc:40;
                ectx.param_names = param_names;
                ectx.param_name_lens = param_name_lens;
                ectx.param_const_vals = param_vals;
                ectx.n_params = n_params_collected;

                ls_bit64 *result = ls_alloc:8;
                ls_bit64 ok = eval_const_expr:s,p:p,id:rcp[ri],ctx:ectx,out_val:result;

                or (ok == 1 && result[0] == 0) {
                    // guard 违反，拼消息（v2.0：中文 + 正确写法 hint）
                    ls_bit64 mp = rmp[ri];
                    ls_bit64 ml = rml[ri];
                    // 消息 = "@EnterMust 违反：调用 '" + fname + "' 时条件不满足"
                    ls_bit64 p1 = 28;   // "@EnterMust 违反：调用 '"
                    ls_bit64 p2 = 20;   // "' 时条件不满足"
                    ls_bit64 total = p1 + fname_len + p2;
                    ls_mem *buf = ls_alloc:(total + 1);
                    ls_bit64 bp = buf;
                    put_str:bp,src:"@EnterMust 违反：调用 '",n:p1;
                    ls_memcpy:(bp + p1),src:fname_ptr,n:fname_len;
                    put_str:(bp + p1 + fname_len),src:"' 时条件不满足",n:p2;
                    // hint = 两段拼：固定前段 + fname + 固定后段
                    ls_bit64 h1 = 84;   // "被调函数声明了 @EnterMust，调用点的实参违反了契约。\n调用点："
                    ls_bit64 h2 = 22;   // "(...)\n正确写法：\n"
                    ls_bit64 h3 = 22;   // "  or (条件满足) { "
                    ls_bit64 h4 = 41;   // "(...); }\n  or (1) { 处理非法实参 };"
                    ls_bit64 hlen = h1 + fname_len + h2 + h3 + fname_len + h4;
                    ls_mem *hb = ls_alloc:(hlen + 1);
                    ls_bit64 hp = hb;
                    put_str:hp,src:"被调函数声明了 @EnterMust，调用点的实参违反了契约。\n调用点：",n:h1;
                    ls_memcpy:(hp + h1),src:fname_ptr,n:fname_len;
                    put_str:(hp + h1 + fname_len),src:"(...)\n正确写法：\n",n:h2;
                    put_str:(hp + h1 + fname_len + h2),src:"  or (条件满足) { ",n:h3;
                    ls_memcpy:(hp + h1 + fname_len + h2 + h3),src:fname_ptr,n:fname_len;
                    put_str:(hp + h1 + fname_len + h2 + h3 + fname_len),src:"(...); }\n  or (1) { 处理非法实参 };",n:h4;
                    ls_bit64 _hv475 = get_ast_line:p,id:id;
                    ls_bit64 _hv476 = get_ast_col:p,id:id;
                    sema_add_error_ex:s,line:_hv475,col:_hv476,msg_ptr:bp,msg_len:total,hint_ptr:hp,hint_len:hlen;
                };
            };
        };
    };




    return 0;
}



open ls_bit64 check_module:(Sema*)s,p:(Parser*)p,ast_id:(ls_bit64)ast_id{
    symtab_push_scope:s.st;   // scope 0 = 全局

    ls_bit64 n = ast_child_count:p,id:ast_id;
    ls_bit64 i = 0;
    loop (; i < n ; i = i + 1 ;0;) {
        ls_bit64 d = ast_child:p,id:ast_id,i:i;
        ls_bit64 kd = get_ast_kind:p,id:d;
        or (kd == AST_STRUCT_DECL) { check_struct_decl:s,p:p,st:s.st,d:d; };
        or (kd == AST_ENUM_DECL) { check_enum_decl:s,p:p,st:s.st,d:d; };
        or (kd == AST_TYPEDEF_DECL) { check_typedef_decl:p,st:s.st,d:d; };
        or (kd == AST_FUNC_DECL) {
            check_func_decl_s1:s,p:p,st:s.st,d:d,is_main:s.cur_is_main;
            check_func_body:s,p:p,d:d;
        };
        or (kd == AST_VAR_DECL)  { check_var_decl_s1:p,st:s.st,d:d; };
    };


    symtab_pop_scope:s.st;
    return 0;
}


// ============================================================
// S1: dump_sema —— 对齐 C 版 ls_symtab_dump
//   === Symbol Table ===
//   scope depth=N n_symbols=M
//     [i] KIND       name  depth=N
// ============================================================
open ls_bit64 dump_sema:(Parser*)p,st:(SymTab*)st{
    ls_emit_print_str:"=== Symbol Table ===\n";

    // 数 scope 0 的符号
    ls_bit64 n_in_scope0 = 0;
    ls_bit64 j = 0;
    ls_bit64 ss[] = st.sym_scope;
    loop (; j < st.n_syms ; j = j + 1 ;0;) {
        or (ss[j] == 0) { n_in_scope0 = n_in_scope0 + 1; };
    };


    ls_emit_print_str:"scope depth=";
    ls_print_int:0;
    ls_emit_print_str:" n_symbols=";
    ls_print_int:n_in_scope0;
    ls_print_ln:;

    // 打印 scope 0 的符号
    j = 0;
    ls_bit64 local_i = 0;
    loop (; j < st.n_syms ; j = j + 1 ;0;) {
        or (ss[j] == 0) {
            ls_emit_print_str:"  [";
            ls_print_int:local_i;
            ls_emit_print_str:"] ";

            ls_bit64 sk[] = st.sym_kind;
            ls_bit64 k = sk[j];
            ls_bit64 kn = kind_name:k;
            ls_bit64 knl = kind_name_len:k;
            ls_print_str:kn,len:knl;
            // ⚠️ 必须 ls_bit64_symbol：ls_bit64 无符号，-1 会变成 2^64-1 → 死循环
            ls_bit64_symbol pad = 10 - knl;
            or (pad < 0) { pad = 0; };
            ls_bit64 pi = 0;
            loop (; pi < pad ; ;) { ls_emit_print_str:" "; pi = pi + 1; };
            ls_emit_print_str:" ";

            ls_bit64 snp[] = st.sym_name_ptr;
            ls_bit64 snl[] = st.sym_name_len;
            ls_bit64 nlen = snl[j];
            ls_print_str:snp[j],len:nlen;
            // ⚠️ 必须 ls_bit64_symbol（同上）
            ls_bit64_symbol n_pad = 6 - nlen;
            or (n_pad < 0) { n_pad = 0; };
            ls_bit64 np_i = 0;
            loop (; np_i < n_pad ; ;) { ls_emit_print_str:" "; np_i = np_i + 1; };
            ls_emit_print_str:" depth=";
            ls_print_int:0;
            ls_print_ln:;

            local_i = local_i + 1;
        };
    };

    return 0;
}


// ============================================================
// ★ 2026-12-08 架构A：词法分析委托 lexer_ls（同 parser 桥接）
// ============================================================
open ls_bit64 sema_tokenize:(Parser *)p{
    Lexer *lx = ls_alloc:256;
    lx.src       = p.src;
    lx.src_len   = p.src_len;
    lx.pos       = 0;
    lx.line      = 1;
    lx.col       = 1;
    lx.tok_kind    = p.tok_kind;
    lx.tok_offset  = p.tok_offset;
    lx.tok_line    = p.tok_line;
    lx.tok_col     = p.tok_col;
    lx.tok_int     = p.tok_int;
    lx.tok_str_ptr = p.tok_str_ptr;
    lx.tok_str_len = p.tok_str_len;
    lx.tok_count   = 0;
    lx.tok_cap     = p.tok_cap;
    lx.status      = 0;

    tokenize:lx;

    p.tok_kind    = lx.tok_kind;
    p.tok_offset  = lx.tok_offset;
    p.tok_line    = lx.tok_line;
    p.tok_col     = lx.tok_col;
    p.tok_int     = lx.tok_int;
    p.tok_str_ptr = lx.tok_str_ptr;
    p.tok_str_len = lx.tok_str_len;
    p.tok_count   = lx.tok_count;
    p.tok_cap     = lx.tok_cap;
    p.status      = lx.status;
    p.err_line    = lx.err_line;
    p.err_col     = lx.err_col;
    p.err_msg_ptr = lx.err_msg_ptr;
    p.err_msg_len = lx.err_msg_len;
    return 0;
}



// ============================================================
// AST getter
// ============================================================

ls_bit64 get_ast_line:(Parser*)p,id:(ls_bit64)id{
    ls_bit64 a[] = p.ast_line;
    return a[id];
}

ls_bit64 get_ast_col:(Parser*)p,id:(ls_bit64)id{
    ls_bit64 a[] = p.ast_col;
    return a[id];
}


// 绑定式调用 f:实参,标签:实参（新式标签调用）
// 算术/比较/位运算符 token（对齐 C tok_is_arith_op）
ls_bit64 sema_tok_is_arith:(ls_bit64)k{
    or (k == TOK_PLUS) { return 1; }
    or (k == TOK_MINUS) { return 1; }
    or (k == TOK_STAR) { return 1; }
    or (k == TOK_SLASH) { return 1; }
    or (k == TOK_PERCENT) { return 1; }
    or (k == TOK_EQ) { return 1; }
    or (k == TOK_NE) { return 1; }
    or (k == TOK_LT) { return 1; }
    or (k == TOK_GT) { return 1; }
    or (k == TOK_LE) { return 1; }
    or (k == TOK_GE) { return 1; }
    or (k == TOK_AMP) { return 1; }
    or (k == TOK_PIPE) { return 1; }
    or (k == TOK_CARET) { return 1; }
    or (k == TOK_SHL) { return 1; }
    or (k == TOK_SHR) { return 1; }
    or (1){return 0;};
}

// ============================================================
// sema CLI 入口（2026-12-08 误删后找回，sema_tokenize→parser_tokenize）
// ============================================================
open ls_bit64 sema_run:(ls_bit64)argc,argv:(ls_bit64)argv{
    ls_arena_init:16777216;   // 16MB

    // v2.0（2026-11-11）：扫描契约开关，与 C 侧 main.c 对齐
    //   --strict-contract / --no-strict-contract
    //   --no-contract      （阶段1 检查关，阶段2/3 不受影响）
    // 注意：选项可能在 path 之前或之后，所以先全扫一遍，再取第一个非选项当 path。
    ls_bit64 path = 0;
    ls_bit64 ai = 1;
    loop (; ai < argc ; ai = ai + 1;) {
        ls_bit64 a = ls_argv_at:argv,i:ai;
        ls_bit64 al = ls_strlen:a;
        ls_bit64 _hv291 = as_lit:"--strict-contract";
        or ((str_eq:a,len:al,lit:_hv291,lit_len:17) == 1) { g_contract_strict = 1; };
        ls_bit64 _hv292 = as_lit:"--no-strict-contract";
        or ((str_eq:a,len:al,lit:_hv292,lit_len:20) == 1) { g_contract_strict = 0; };
        ls_bit64 _hv293 = as_lit:"--no-contract";
        or ((str_eq:a,len:al,lit:_hv293,lit_len:13) == 1) { g_contract_check = 0; };
        ls_bit64 _hv294 = as_lit:"--contract";
        or ((str_eq:a,len:al,lit:_hv294,lit_len:10) == 1) { g_contract_check = 1; };
        or (path == 0 && al > 0 && (ls_char_at:a,i:0) != 45) { path = a; };
    };

    or (path == 0) { path = ls_argv_at:argv,i:1; };
    ls_bit64_size path_len = ls_strlen:path;

    Loader *l = loader_new:;
    collect_modules:l,path:path,path_len:path_len;   // 模块先加载（依赖在前、入口在后）

    // S0：只 parse + 每个模块建空 SymTab + 空 dump
    // S1：在 parse 之后加 check_module
    SymTab *st = symtab_new:;
    Sema *s = sema_new:st;

    ls_bit64 i = 0;
    loop (; i < l.n_mods ; i = i + 1 ;0;) {
        ls_bit64 mp[] = l.mod_paths;
        ls_bit64 ml[] = l.mod_path_lens;
        ls_bit64 path_i = mp[i];
        ls_bit64 path_len_i = ml[i];

        ls_bit64_symbol fd = ls_open:path_i,flags:0,mode:0;
        or (fd < 0) {
            ls_emit_print_str:"错误：无法打开文件\n";
            return 0;
        };
        ls_mem *bm = ls_alloc:1048576;
        ls_bit64 buf = bm;
        ls_bit64 n = ls_read:fd,buf:buf,len:1048576;
        ls_close:fd;

        Parser *p = parser_new:buf,src_len:n,init_cap:256;
        parser_tokenize:p;
        ls_bit64 ast_id = parse_module:p;

        or (p.status != 0) {
            // 对齐 C 版：parse error: path:line:col: msg
            ls_emit_print_str:"解析错误： ";
            ls_print_str:path_i,len:path_len_i;
            ls_emit_print_str:":";
            ls_print_int:p.err_line;
            ls_emit_print_str:":";
            ls_print_int:p.err_col;
            ls_emit_print_str:": ";
            ls_print_str:p.err_msg_ptr,len:p.err_msg_len;
            ls_print_ln:;
            or (p.err_hint_len > 0) {
                ls_print_str:p.err_hint_ptr,len:p.err_hint_len;
                ls_print_ln:;
            };
            return 0;
        };

        // ★ 2026-12-13（修 BUG-1）：主模块 = 最后一个（依赖在前、入口在后）
        or (i == l.n_mods - 1) { s.cur_is_main = 1; }
        or (i != l.n_mods - 1) { s.cur_is_main = 0; };
        ls_bit64 _muid = sema_mod_uid:l,idx:i;
        sema_set_cur_module:s,m:_muid;
        check_module:s,p:p,ast_id:ast_id;
        or (s.n_errors > 0) {
            // 打错误
            ls_bit64 ei = 0;
            loop (; ei < s.n_errors ; ; ;) {
                ls_print_str:path_i,len:path_len_i;
                ls_emit_print_str:":";
                ls_bit64 el[]  = s.err_line;
                ls_bit64 ec[]  = s.err_col;
                ls_bit64 emp[] = s.err_msg_ptr;
                ls_bit64 eml[] = s.err_msg_len;
                ls_print_int:el[ei];
                ls_emit_print_str:":";
                ls_print_int:ec[ei];
                ls_emit_print_str:": error: ";
                ls_print_str:emp[ei],len:eml[ei];
                ls_print_ln:;
                // v3.1：带「正确写法」hint
                ls_bit64 ehp[] = s.err_hint_ptr;
                ls_bit64 ehl[] = s.err_hint_len;
                or (ehl[ei] > 0) {
                    ls_print_str:ehp[ei],len:ehl[ei];
                    ls_print_ln:;
                };
                ei = ei + 1;
            };


            // 不再 dump_sema，直接退出
            return 1;
        } or (1) {
            ls_emit_print_str:"=== SEMA: ";
            ls_bit64 pk = 0;
            loop (; pk < path_len_i ; ; ;) {
                ls_print_str:(path_i + pk),len:1;
                pk = pk + 1;
            };

            ls_emit_print_str:" ===\n";
            dump_sema:p,st:st;
        };

    };




    return 0;
}

// ============================================================
// 跨模块两遍检查（从 main.ls 迁入，2026-12-08）
// ============================================================
open ls_bit64 check_module_decls:(Sema*)s,p:(Parser*)p,ast_id:(ls_bit64)ast_id{
    ls_bit64 n = ast_child_count:p,id:ast_id;
    ls_bit64 i = 0;
    loop (; i < n ; i = i + 1 ;0;) {
        ls_bit64 d = ast_child:p,id:ast_id,i:i;
        ls_bit64 kd = get_ast_kind:p,id:d;
        or (kd == AST_STRUCT_DECL) { check_struct_decl:s,p:p,st:s.st,d:d; };
        or (kd == AST_ENUM_DECL) { check_enum_decl:s,p:p,st:s.st,d:d; };
        or (kd == AST_TYPEDEF_DECL) { check_typedef_decl:p,st:s.st,d:d; };
        or (kd == AST_FUNC_DECL) { check_func_decl_s1:s,p:p,st:s.st,d:d,is_main:s.cur_is_main; };
        or (kd == AST_VAR_DECL)  { check_var_decl_s1:p,st:s.st,d:d; };
    };
    return 0;
}

open ls_bit64 check_module_bodies:(Sema*)s,p:(Parser*)p,ast_id:(ls_bit64)ast_id{
    ls_bit64 n = ast_child_count:p,id:ast_id;
    ls_bit64 i = 0;
    loop (; i < n ; i = i + 1 ;0;) {
        ls_bit64 d = ast_child:p,id:ast_id,i:i;
        ls_bit64 kd = get_ast_kind:p,id:d;
        or (kd == AST_FUNC_DECL) { check_func_body:s,p:p,d:d; };
    };
    return 0;
}

// ★ 2026-12-16（对齐 C 版 module.c:809 多文件模块）：同名模块（mf_part1.ls / mf_part2.ls）
//   共用一个逻辑模块 id；否则 part2 的私有函数看不见 part1 的（visibility 检查按 cur_module）。
open ls_bit64 sema_mod_uid:(Loader *)l,idx:(ls_bit64)idx{
    ls_bit64 *mnp[] = l.mod_names;
    ls_bit64 *mnl[] = l.mod_name_lens;
    ls_bit64 p = 0;
    loop (; p < idx ; p = p + 1 ;0;) {
        or (mnl[p] == mnl[idx] && (str_eq:mnp[p],len:mnl[p],lit:mnp[idx],lit_len:mnl[idx]) == 1) {
            return p;
        };
    };
    return idx;
}
