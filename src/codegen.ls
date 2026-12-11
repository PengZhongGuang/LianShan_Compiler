// ============================================================
// codegen.ls —— 自举编译器第 5 层：代码生成
//   把 IR 翻译为 x86_64 汇编并输出。import 提供类型/解析/IR 的模块
//   （ast_def / util_pure 及各层），不复制别层定义。
// ============================================================
module codegen;

// ============================================================
// 2026-12-08：改为纯 codegen 库，import 提供类型/解析/IR 的模块（与 ir.ls 同思路）
//   去重：删除从 ir_ls/sema_ls/ast_def_ls/lexer_ls 复制的 12 个定义 + 25 个函数
// ============================================================
import ast_def;
import util_pure;
import ir;
import sema;
import lexer;
import parser;

// ===== 前向声明：IR 层的字段访问/数组扩容/SoA 视图（ir.ls 中定义但非 open）=====
ls_mem * ir_grow_arr:(ls_bit64*)old,old_bytes:(ls_bit64)old_bytes,new_bytes:(ls_bit64)new_bytes;
ls_bit64 vreg_get_float:(IrBuilder*)ib,fid:(ls_bit64)fid,vreg:(ls_bit64)vreg;
ls_bit64 vreg_get_unsigned:(IrBuilder*)ib,fid:(ls_bit64)fid,vreg:(ls_bit64)vreg;


// ===== IrOp 枚举（codegen 需要）；值与 C 版 src/ir/ir.h / ir.ls 一致 =====
bitSort IrOp {
    IR_NOP              = 0,
    IR_MOV              = 1,
    IR_LOAD             = 2,
    IR_STORE            = 3,
    IR_ADDR             = 4,
    IR_ADD              = 5,
    IR_SUB              = 6,
    IR_MUL              = 7,
    IR_DIV              = 8,
    IR_MOD              = 9,
    IR_NEG              = 10,
    IR_MOV_F            = 11,
    IR_ADD_F            = 12,
    IR_SUB_F            = 13,
    IR_MUL_F            = 14,
    IR_DIV_F            = 15,
    IR_F2I              = 16,
    IR_CMP_EQ_F         = 17,
    IR_CMP_NE_F         = 18,
    IR_CMP_LT_F         = 19,
    IR_CMP_GT_F         = 20,
    IR_CMP_LE_F         = 21,
    IR_CMP_GE_F         = 22,
    IR_AND              = 23,
    IR_OR               = 24,
    IR_XOR              = 25,
    IR_NOT              = 26,
    IR_SHL              = 27,
    IR_SHR              = 28,
    IR_CMP_EQ           = 29,
    IR_CMP_NE           = 30,
    IR_CMP_LT           = 31,
    IR_CMP_GT           = 32,
    IR_CMP_LE           = 33,
    IR_CMP_GE           = 34,
    IR_LABEL            = 35,
    IR_JUMP             = 36,
    IR_JUMP_IF          = 37,
    IR_JUMP_IF_NOT      = 38,
    IR_PARAM            = 39,
    IR_CALL             = 40,
    IR_RET              = 41,
    IR_STR              = 42,
    IR_SWITCH           = 43,
    IR_CASE             = 44,
    IR_DEFAULT          = 45,
    IR_END_SWITCH       = 46,
    IR_GLOBAL           = 47,
    IR_I2F              = 48,
    IR_TRUNC            = 49,
    IR_CONTRACT_CHECK   = 50,
    IR_PROTOCOL_PRINT   = 51,
    IR_F32_TO_F64       = 52,
    IR_F64_TO_F32       = 53,
    IR_COPY_N           = 54,
    IR_EXT_GLOBAL_ADDR  = 55,
    IR_OP_COUNT         = 56
}

// ===== codegen 自身用到的运行时 I/O（baselib 提供；签名显式声明，链接交给 baselib）=====
extern ls_bit64 ls_print_str_fd:(ls_bit64)fd,buf:(ls_bit64)buf,len:(ls_bit64)len;
extern ls_bit64 ls_print_int_fd:(ls_bit64)fd,x:(ls_bit64)x;
extern ls_bit64 ls_print_uint:(ls_bit64)x;

// ============================================================
// 输出辅助：cg_puts(cg, s, n) 写 n 字节到 cg.out_fd（<=0 退回 stdout=1）
//   —— 原文件三参调用 `emit(cg, "字面量", n)` 的真实语义（x86 调用约定下
//      多出的 cg 参数被忽略，余下 (ptr,n) 落到 ls_print_str_fd 的默认 fd）。
//   emit 这个名字来自 lexer.ls（4 参），此前被同名遮蔽，去重时改名并补实体。
// ============================================================
ls_bit64 cg_puts(Codegen *cg, ls_bit8 *p, ls_bit64 n){
    ls_bit64 fd = cg.out_fd;
    or (fd <= 0) { fd = 1; };
    ls_bit64 vp = p;
    return ls_print_str_fd(fd, vp, n);
}


// ============================================================
// IrContractType（与 C 版 src/ir/ir.h 逐项对齐）
// ============================================================
bitSort IrContractType {
    IR_CONTRACT_GUARD       = 0,
    IR_CONTRACT_ENSURE      = 1,
    IR_CONTRACT_CALL        = 2     // v3.0 调用点契约（@fun），.proof type=7
}

// ============================================================
// S6.2: Codegen 结构（照 C 版 ls_codegen）
// ============================================================
open bitGroup Codegen {
    // 输出 / 选项
    ls_bit64 verbose;
    ls_bit64 emit_comments;
    ls_bit64 stack_align;
    ls_bit64 out_fd;

    // 状态
    ls_bit64 label_counter;
    ls_bit64 current_func_ptr;
    ls_bit64 current_func_len;
    ls_bit64 current_fn_idx;

    // 字符串常量表（SoA）
    ls_bit64 *str_ptr;
    ls_bit64 *str_len;
    ls_bit64 n_strings;
    ls_bit64 cap_strings;

    // regalloc（SoA，vreg → 栈槽偏移 / 大小）
    ls_bit64 *ra_slot;
    ls_bit64 *ra_size;
    ls_bit64 ra_frame_size;
    ls_bit64 ra_max_vreg;

    // 错误
    ls_bit64 err_msg_ptr;
    ls_bit64 err_msg_len;
    // 2026-12-08 迁移：模块级变量表（GLOBAL 发射用）；原挂在 IrBuilder 上，去重时补到 Codegen
    ls_bit64 *gvar_name_ptr;
    ls_bit64 *gvar_name_len;
    ls_bit64 *gvar_sym_len;
    ls_bit64 *gvar_is_float;
    ls_bit64 *gvar_is_ptr;
    ls_bit64 n_gvars;
    ls_bit64 cap_gvars;
    ls_bit64 st_gvars;
}


open bitGroup StrBuf {
    ls_bit64 ptr;
    ls_bit64 len;
    ls_bit64 cap;
}

ls_bit64 sb_new(){
    ls_mem *sbm = ls_alloc(32);
    ls_bit64 sb = sbm;
    ls_bit64 *sbp[] = sb;
    sbp[0] = 0;   // ptr
    sbp[1] = 0;   // len
    sbp[2] = 0;   // cap
    return sb;
}

ls_bit64 sb_append(ls_bit64 sb, ls_bit64 ptr, ls_bit64 len){
    ls_bit64 *sbp[] = sb;
    ls_bit64_size old_len = sbp[1];
    ls_bit64_size new_len = old_len + len;
    ls_bit64 cap = sbp[2];
    or (new_len > cap) {
        ls_bit64 new_cap = cap * 2;
        or (new_cap < new_len) { new_cap = new_len + 64; };
        ls_bit64 np = ls_alloc(new_cap);   // ls_bit64
        ls_bit64 np_dp = np;
        or (old_len > 0) {
            ls_memcpy(np_dp, sbp[0], old_len);
        };
        sbp[0] = np;
        sbp[2] = new_cap;
    };
    ls_memcpy(sbp[0] + old_len, ptr, len);
    sbp[1] = new_len;
    return 0;
}

ls_bit64 sb_applit(ls_bit64 sb, ls_bit8 *lit, ls_bit64 len){
    ls_bit64 la = lit;
    return sb_append(sb, la, len);
}

ls_bit64 mc_lit(ls_bit64 dst, ls_bit8 *lit, ls_bit64 n){
    ls_bit64 la = lit;
    return ls_memcpy(dst, la, n);
}
ls_bit64 ast_op_name_ptr(ls_bit64 op){
    or (op == 1)  { return "+"; };
    or (op == 2)  { return "-"; };
    or (op == 3)  { return "*"; };
    or (op == 4)  { return "/"; };
    or (op == 5)  { return "%"; };
    or (op == 6)  { return "-"; };   // NEG
    or (op == 7)  { return "&"; };
    or (op == 8)  { return "|"; };
    or (op == 9)  { return "^"; };
    or (op == 10) { return "~"; };
    or (op == 11) { return "<<"; };
    or (op == 12) { return ">>"; };
    or (op == 13) { return "&&"; };
    or (op == 14) { return "||"; };
    or (op == 15) { return "!"; };
    or (op == 16) { return "=="; };
    or (op == 17) { return "!="; };
    or (op == 18) { return "<"; };
    or (op == 19) { return ">"; };
    or (op == 20) { return "<="; };
    or (op == 21) { return ">="; };
    or (op == 22) { return "="; };
    or (op == 23) { return "+="; };
    or (op == 24) { return "-="; };
    or (op == 25) { return "*="; };
    or (op == 26) { return "/="; };
    or (op == 27) { return "%="; };
    return "?";
}

// ============================================================
// ast_to_str_buf：AST 转文本（写进 StrBuf）
// ============================================================
ls_bit64 ast_to_str_buf(Parser *p, ls_bit64 ast_id, ls_bit64 sb){
    or (ast_id == 0) { return 0; };
    ls_bit64 sbf = sb;   // ★按值复制：ls_bit64 传参再赋局部会污染形参
    ls_bit64 kind = get_ast_kind(p, ast_id);

        or (kind == AST_INT_LIT) {
        ls_bit64 v = get_ast_int(p, ast_id);
        ls_bit64 buf = ls_alloc(32);
        // ⚠️ 必须用有符号：ls_bit64 无符号，v < 0 恒 false
        ls_bit64_symbol neg = 0;
        ls_bit64_symbol sv = v;
        or (sv < 0) { neg = 1; sv = 0 - sv; };
        ls_bit64 nd = 0;
        or (sv == 0) {
            // 写 '0' 到 buf[0]
            ls_bit64 tmp0 = ls_alloc(8);
            ls_bit64 *tp0[] = tmp0;
            ls_bit64 bv0 = buf;
            ls_bit64 tv0 = tmp0;
            ls_memcpy(bv0, tv0, 1);
            nd = 1;
        };
        loop (; sv > 0 ; ; ;) {
            ls_bit64 digit = (sv % 10) + 48;
            ls_bit64 tmp = ls_alloc(8);
            ls_bit64 tp = tmp;
            tp = digit;
            ls_bit64 bv = buf;
            ls_bit64 nv = nd;
            ls_bit64 bv_dp = bv;
            ls_bit64 tmp_sv = tmp;
            ls_memcpy(bv_dp + nv, tmp_sv, 1);   // 逐字节写
            nd = nd + 1;
            sv = sv / 10;
        };
        or (neg == 1) { sb_applit(sbf, "-", 1); };
        ls_bit64 di = nd;
        loop (; di > 0 ; ; ;) {
            di = di - 1;
            ls_bit64 bv2_dp = buf;
            sb_append(sbf, bv2_dp + di, 1);   // 逐字节读
        };
        return 0;
    };

    or (kind == AST_IDENT) {
        ls_bit64 n_ptr = get_ast_name_ptr(p, ast_id);
        ls_bit64_size n_len = get_ast_name_len(p, ast_id);
        ls_bit64 n_ptr_pa = n_ptr;
        sb_append(sbf, n_ptr_pa, n_len);
        return 0;
    };

    or (kind == AST_BINARY) {
        sb_applit(sbf, "(", 1);
        ls_bit64 lhs = get_ast_child1(p, ast_id);
        ast_to_str_buf(p, lhs, sbf);
        sb_applit(sbf, " ", 1);
        ls_bit64 op = get_ast_op(p, ast_id);
        ls_bit64 op_ptr = ast_op_name_ptr(op);
        ls_bit64_size op_len = ast_op_name_len(op);
        ls_bit64 op_ptr_pa = op_ptr;
        sb_append(sbf, op_ptr_pa, op_len);
        sb_applit(sbf, " ", 1);
        ls_bit64 rhs = get_ast_child2(p, ast_id);
        ast_to_str_buf(p, rhs, sbf);
        sb_applit(sbf, ")", 1);
        return 0;
    };

    or (kind == AST_UNARY) {
        sb_applit(sbf, "(", 1);
        ls_bit64 op_2 = get_ast_op(p, ast_id);
        ls_bit64 op_ptr_2 = ast_op_name_ptr(op_2);
        ls_bit64 op_len_2 = ast_op_name_len(op_2);
        ls_bit64 op_ptr_2_pa = op_ptr_2;
        sb_append(sbf, op_ptr_2_pa, op_len_2);
        ls_bit64 operand = get_ast_child1(p, ast_id);
        ast_to_str_buf(p, operand, sbf);
        sb_applit(sbf, ")", 1);
        return 0;
    };

    or (kind == AST_CALL) {
        ls_bit64 callee = get_ast_child1(p, ast_id);
        ast_to_str_buf(p, callee, sbf);
        sb_applit(sbf, "(", 1);
        ls_bit64 n = ast_child_count(p, ast_id);
        ls_bit64 ai = 0;
        loop (; ai < n ; ; ;) {
            or (ai > 0) { sb_applit(sbf, ", ", 2); };
            ls_bit64 arg = ast_child(p, ast_id, ai);
            ast_to_str_buf(p, arg, sbf);
            ai = ai + 1;
        };
        sb_applit(sbf, ")", 1);
        return 0;
    };

    or (kind == AST_MEMBER_ACCESS) {
        ls_bit64 base = get_ast_child1(p, ast_id);
        ast_to_str_buf(p, base, sbf);
        sb_applit(sbf, ".", 1);
        ls_bit64 f_ptr = get_ast_name_ptr(p, ast_id);
        ls_bit64_size f_len = get_ast_name_len(p, ast_id);
        ls_bit64 f_ptr_pa = f_ptr;
        sb_append(sbf, f_ptr_pa, f_len);
        return 0;
    };

    or (kind == AST_ARRAY_SUBSCRIPT) {
        ls_bit64 arr = get_ast_child1(p, ast_id);
        ast_to_str_buf(p, arr, sbf);
        sb_applit(sbf, "[", 1);
        ls_bit64 idx = get_ast_child2(p, ast_id);
        ast_to_str_buf(p, idx, sbf);
        sb_applit(sbf, "]", 1);
        return 0;
    };

    or (kind == AST_ADDR) {
        sb_applit(sbf, "&", 1);
        ls_bit64 operand_2 = get_ast_child1(p, ast_id);
        ast_to_str_buf(p, operand_2, sbf);
        return 0;
    };

    or (kind == AST_DEREF) {
        sb_applit(sbf, "*", 1);
        ls_bit64 operand_3 = get_ast_child1(p, ast_id);
        ast_to_str_buf(p, operand_3, sbf);
        return 0;
    };

    sb_applit(sbf, "<expr>", 6);
    return 0;
}

ls_bit64 ast_op_name_len(ls_bit64 op){
    or (op == 1)  { return 1; };
    or (op == 2)  { return 1; };
    or (op == 3)  { return 1; };
    or (op == 4)  { return 1; };
    or (op == 5)  { return 1; };
    or (op == 6)  { return 1; };
    or (op == 7)  { return 1; };
    or (op == 8)  { return 1; };
    or (op == 9)  { return 1; };
    or (op == 10) { return 1; };
    or (op == 11) { return 2; };
    or (op == 12) { return 2; };
    or (op == 13) { return 2; };
    or (op == 14) { return 2; };
    or (op == 15) { return 1; };
    or (op == 16) { return 2; };
    or (op == 17) { return 2; };
    or (op == 18) { return 1; };
    or (op == 19) { return 1; };
    or (op == 20) { return 2; };
    or (op == 21) { return 2; };
    or (op == 22) { return 1; };
    or (op == 23) { return 2; };
    or (op == 24) { return 2; };
    or (op == 25) { return 2; };
    or (op == 26) { return 2; };
    or (op == 27) { return 2; };
    return 1;
}
// ============================================================
// S6.2: 寄存器名
// RAX=0, RCX=1, RDX=2, RBX=3, RSP=4, RBP=5, RSI=6, RDI=7
// ============================================================
ls_bit64 lit_pr(ls_bit64 fd, ls_bit8 *p, ls_bit64 n){
    ls_bit64 vp = p;
    return ls_print_str_fd(fd, vp, n);
}

ls_bit64 print_reg_name64_fd(ls_bit64 fd, ls_bit64 reg){
    or (reg == 0) { lit_pr(fd, "rax", 3); return 0; };
    or (reg == 1) { lit_pr(fd, "rcx", 3); return 0; };
    or (reg == 2) { lit_pr(fd, "rdx", 3); return 0; };
    or (reg == 3) { lit_pr(fd, "rbx", 3); return 0; };
    or (reg == 4) { lit_pr(fd, "rsp", 3); return 0; };
    or (reg == 5) { lit_pr(fd, "rbp", 3); return 0; };
    or (reg == 6) { lit_pr(fd, "rsi", 3); return 0; };
    or (reg == 7) { lit_pr(fd, "rdi", 3); return 0; };
    or (reg == 8) { lit_pr(fd, "r8", 2); return 0; };    // S6.8 新增
    or (reg == 9) { lit_pr(fd, "r9", 2); return 0; };    // S6.8 新增
    return 0;
}


// ============================================================
// S6.2: emit / emit_label / emit_comment
// 注：连山没有 vfprintf，emit 只输出纯文本（调用方拼好格式）

// ------------------------------------------------------------
// emit_str(cg, s): 把以 \0 结尾的字符串写到 cg->out_fd
//   out_fd<=0 时退回 stdout（fd 1），便于 dump 场景复用
// ------------------------------------------------------------
ls_bit64 emit_str(Codegen *cg, ls_bit8 *s_ptr, ls_bit64 n){
    ls_bit64 vp = s_ptr;
    return ls_print_str_fd(cg.out_fd, vp, n);
}


ls_bit64 emit_label(Codegen *cg, ls_bit64 label){
    cg_puts(cg, ".L_", 3);
    ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
    cg_puts(cg, "_", 1);
    ls_print_int_fd(cg.out_fd, label);
    cg_puts(cg, ":\n", 2);
    return 0;
}

// ============================================================
// S8.11：switch 态（or 链分派）——与 C 版 emit_switch_block 逐项对齐
//
// 输入：SWITCH v_x / CASE k,.L / ... / DEFAULT .L / END_SWITCH
// 输出：稠密走跳转表（段内偏移表），稀疏走 cmp+je 直落
// ============================================================

// 十进制字符串（带可选负号）→ 整数。用于把 CASE 标签里的比较常量还原成数值。
ls_bit64 sw_str_to_int(ls_bit64 p, ls_bit64 len){
    or (len <= 0) { return 0; };
    ls_bit64 *buf[] = p;
    ls_bit64 neg = 0;
    ls_bit64 i = 0;
    ls_bit64 c0 = buf[0];
    or (c0 == 45) { neg = 1; i = 1; };   // '-'
    ls_bit64 v = 0;
    ls_bit64 c = 0;
    ls_bit64 done = 0;
    loop (; i < len ; ; ;) {
        c = buf[i];
        or (done == 0) {
            or (c < 48) { done = 1; };
            or (c > 57) { done = 1; };
            or (done == 0) {
                v = v * 10 + (c - 48);
                i = i + 1;
            };
        };
        or (done == 1) { i = len; };
    };
    or (neg == 1) { v = 0 - v; };
    return v;
}

ls_bit64 emit_switch_block(Codegen *cg, IrBuilder *ib, ls_bit64 sw_idx){
    IrInstSoA *is = ib.insts;
    ls_bit64 *op_arr[]        = is.op;
    ls_bit64 *dst_arr[]       = is.dst;
    ls_bit64 *src1_arr[]      = is.src1;
    ls_bit64 *imm_arr[]       = is.imm;
    ls_bit64 *label_ptr_arr[] = is.label_ptr;
    ls_bit64 *label_len_arr[] = is.label_len;
    ls_bit64 *next_arr[]      = is.next;

    ls_bit64 sel = src1_arr[sw_idx];

    // 收集 CASE（最多 64 个）：key 用 label 文本转数字
    ls_bit64 keys[64];
    ls_bit64 labels[64];
    ls_bit64 n = 0;
    ls_bit64 label_default = 0 - 1;

    ls_bit64 cur = next_arr[sw_idx];
    loop (; cur != 0 && op_arr[cur] == IR_CASE ; ; ;) {
        or (n < 64) {
            keys[n]   = sw_str_to_int(label_ptr_arr[cur], label_len_arr[cur]);
            labels[n] = imm_arr[cur];
            n = n + 1;
        };
        cur = next_arr[cur];
    };
    or (cur != 0 && op_arr[cur] == IR_DEFAULT) {
        label_default = imm_arr[cur];
        cur = next_arr[cur];
    }
    or (cur != 0 && op_arr[cur] == IR_END_SWITCH) {
        cur = next_arr[cur];
    }

    // 没有活臂 → 不生成任何跳转
    or (n == 0) { return cur; };

    // 求 min / max
    ls_bit64 kmin = keys[0];
    ls_bit64 kmax = keys[0];
    ls_bit64 i = 1;
    loop (; i < n ; ; ;) {
        or (keys[i] < kmin) { kmin = keys[i]; };
        or (keys[i] > kmax) { kmax = keys[i]; };
        i = i + 1;
    };
    ls_bit64 span = kmax - kmin;

    // 稠密：臂数 >= 4，跨度 <= 4096 且 <= 4*臂数
    ls_bit64 dense = 0;
    or (n >= 4 && span <= 4096 && span <= n * 4) { dense = 1; };

    load_vreg(cg, 0, sel);   // RAX = 被分派值

    or (dense == 1) {
        ls_bit64 jt_id = cg.label_counter;
        cg.label_counter = jt_id + 1;

        cg_puts(cg, "    sub $", 9);
        ls_print_int_fd(cg.out_fd, kmin);
        cg_puts(cg, ", %rax\n", 7);
        cg_puts(cg, "    cmp $", 9);
        ls_print_int_fd(cg.out_fd, span);
        cg_puts(cg, ", %rax\n", 7);
        cg_puts(cg, "    ja .L_", 10);
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        cg_puts(cg, "_", 1);
        ls_print_int_fd(cg.out_fd, label_default);
        cg_puts(cg, "\n", 1);
        cg_puts(cg, "    lea .Ljt_", 13);
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        cg_puts(cg, "_", 1);
        ls_print_int_fd(cg.out_fd, jt_id);
        cg_puts(cg, "(%rip), %rcx\n", 13);
        cg_puts(cg, "    mov (%rcx,%rax,8), %rax\n", 28);
        cg_puts(cg, "    add %rcx, %rax\n", 19);
        cg_puts(cg, "    jmp *%rax\n", 14);

        // 跳转表：段内偏移（.quad 目标 - 表基址），macOS 才不会全零
        cg_puts(cg, ".p2align 3\n", 11);
        cg_puts(cg, ".Ljt_", 5);
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        cg_puts(cg, "_", 1);
        ls_print_int_fd(cg.out_fd, jt_id);
        cg_puts(cg, ":\n", 2);

        ls_bit64 v = kmin;
        loop (; v <= kmax ; ; ;) {
            ls_bit64 target = label_default;
            ls_bit64 j = 0;
            loop (; j < n ; ; ;) {
                or (keys[j] == v) { target = labels[j]; j = n; };
                or (keys[j] != v) { j = j + 1; };
            };
            cg_puts(cg, "    .quad .L_", 13);
            ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
            cg_puts(cg, "_", 1);
            ls_print_int_fd(cg.out_fd, target);
            cg_puts(cg, " - .Ljt_", 8);
            ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
            cg_puts(cg, "_", 1);
            ls_print_int_fd(cg.out_fd, jt_id);
            cg_puts(cg, "\n", 1);
            v = v + 1;
        };
        return cur;
    };

    // 稀疏：cmp + je 直落
    i = 0;
    loop (; i < n ; ; ;) {
        cg_puts(cg, "    cmp $", 9);
        ls_print_int_fd(cg.out_fd, keys[i]);
        cg_puts(cg, ", %rax\n", 7);
        cg_puts(cg, "    je .L_", 10);
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        cg_puts(cg, "_", 1);
        ls_print_int_fd(cg.out_fd, labels[i]);
        cg_puts(cg, "\n", 1);
        i = i + 1;
    };
    cg_puts(cg, "    jmp .L_", 11);
    ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
    cg_puts(cg, "_", 1);
    ls_print_int_fd(cg.out_fd, label_default);
    cg_puts(cg, "\n", 1);

    return cur;
}

ls_bit64 emit_comment(Codegen *cg, ls_bit64 fmt_ptr, ls_bit64 fmt_len){
    or (cg.emit_comments == 0) { return 0; };
    cg_puts(cg, "    # function ", 15);
    ls_print_str_fd(cg.out_fd, fmt_ptr, fmt_len);
    cg_puts(cg, "\n", 1);
    return 0;
}


// ============================================================
// S6.2: load_vreg / store_vreg
// ============================================================
ls_bit64 load_vreg(Codegen *cg, ls_bit64 dst_reg, ls_bit64 vreg){
    or (vreg < 0 || vreg >= 8192) {
        cg_puts(cg, "    movq $0, %", 14);
        print_reg_name64_fd(cg.out_fd, dst_reg);
        cg_puts(cg, "\n", 1);
        return 0;
    };
    ls_bit64 *rs[] = cg.ra_slot;
    ls_bit64 off = rs[vreg];
    or (off == 0) {
        cg_puts(cg, "    movq $0, %", 14);
        print_reg_name64_fd(cg.out_fd, dst_reg);
        cg_puts(cg, "\n", 1);
        return 0;
    };
    cg_puts(cg, "    mov ", 8);
    ls_print_int_fd(cg.out_fd, off);
    cg_puts(cg, "(%rbp), %", 9);
    print_reg_name64_fd(cg.out_fd, dst_reg);
    cg_puts(cg, "\n", 1);
    return 0;
}

ls_bit64 store_vreg(Codegen *cg, ls_bit64 vreg, ls_bit64 src_reg){
    or (vreg < 0 || vreg >= 8192) { return 0; };
    ls_bit64 *rs[] = cg.ra_slot;
    ls_bit64 off = rs[vreg];
    or (off == 0) { return 0; };
    cg_puts(cg, "    mov %", 9);
    print_reg_name64_fd(cg.out_fd, src_reg);
    cg_puts(cg, ", ", 2);
    ls_print_int_fd(cg.out_fd, off);
    cg_puts(cg, "(%rbp)\n", 7);
    return 0;
}

// ============================================================
// S6.2: ls_codegen_create / destroy / error / set_error
// ============================================================
open Codegen *ls_codegen_create(ls_bit64 out_fd, ls_bit64 emit_comments){
    ls_mem *cgm = ls_alloc(512);
    Codegen *cg = cgm;
    cg.out_fd = out_fd;
    cg.verbose = 0;
    cg.emit_comments = emit_comments;
    cg.stack_align = 1;
    cg.label_counter = 0;
    cg.current_func_ptr = 0;
    cg.current_func_len = 0;
    cg.current_fn_idx = 0;

    ls_bit64 cap = 64;
    ls_bit64 bytes = cap * 8;
    ls_mem *m;
    m = ls_alloc(bytes); cg.str_ptr = m;
    m = ls_alloc(bytes); cg.str_len = m;
    cg.n_strings = 0;
    cg.cap_strings = cap;

    ls_bit64 ra_cap = 8192;
    ls_bit64 ra_bytes = ra_cap * 8;
    m = ls_alloc(ra_bytes); cg.ra_slot = m;
    m = ls_alloc(ra_bytes); cg.ra_size = m;
    // 清零
    ls_bit64 *rs[] = cg.ra_slot;
    ls_bit64 *rz[] = cg.ra_size;
    ls_bit64 i = 0;
    loop (; i < ra_cap ; ; ;) {
        rs[i] = 0;
        rz[i] = 8;
        i = i + 1;
    };
    cg.ra_frame_size = 0;
    cg.ra_max_vreg = 0;

    cg.err_msg_ptr = 0;
    cg.err_msg_len = 0;

    return cg;
}

ls_bit64 ls_codegen_destroy(Codegen *cg){
    // Arena 分配，不 free
    return 0;
}

ls_bit64 ls_codegen_error(Codegen *cg){
    // S6.2 简化：返回固定错误
    return 0;
}

ls_bit64 ls_codegen_set_error(Codegen *cg, ls_bit64 msg_ptr, ls_bit64 msg_len){
    cg.err_msg_ptr = msg_ptr;
    cg.err_msg_len = msg_len;
    return 0;
}



// ============================================================
// S6.3: add_string（照 C 版 add_string）
// 字符串常量表（SoA），返回字符串 id
// ============================================================
ls_bit64 add_string(Codegen *cg, ls_bit64 val_ptr, ls_bit64 val_len){
    or (cg.n_strings >= cg.cap_strings) {
        ls_bit64 new_cap = cg.cap_strings * 2;
        or (new_cap == 0) { new_cap = 8; };
        ls_bit64 old_bytes = cg.cap_strings * 8;

        ls_bit64 new_bytes = new_cap * 8;
        cg.str_ptr = ir_grow_arr(cg.str_ptr, old_bytes, new_bytes);
        cg.str_len = ir_grow_arr(cg.str_len, old_bytes, new_bytes);
        cg.cap_strings = new_cap;
    };
    // 拷到 Arena（不 free）
    ls_bit64 copy = ls_alloc(val_len + 1);
    or (val_len > 0) {
        ls_bit64 copy_dp = copy;
        ls_bit64 val_ptr_sv = val_ptr;
        ls_memcpy(copy_dp, val_ptr_sv, val_len);
    };
    ls_bit64 *sp[] = cg.str_ptr;
    ls_bit64 *sl[] = cg.str_len;
    sp[cg.n_strings] = copy;
    sl[cg.n_strings] = val_len;
    cg.n_strings = cg.n_strings + 1;
    return cg.n_strings - 1;
}

// ============================================================
// S6.3: emit_escaped_ascii（照 C 版 emit_escaped_ascii）
// 输出 .ascii "..."（转义 " \ \n \t \r）
// ============================================================
ls_bit64 emit_escaped_ascii(Codegen *cg, ls_bit64 s_ptr, ls_bit64 s_len){
    // ★ 2026-12-03 补库点：字面量走 emit_str，需 ls_bit64 视图
    ls_bit64 lit_a = "\"";
    cg_puts(cg, "    .ascii \"", 12);
    ls_bit64 i = 0;
    loop (; i < s_len ; ; ;) {
        ls_bit64 c = ls_char_at(s_ptr, i);
        or (c == 34)  { cg_puts(cg, "\\\"", 2); };
        or (c == 92)  { cg_puts(cg, "\\\\", 2); };
        or (c == 10)  { cg_puts(cg, "\\n", 2); };
        or (c == 9)   { cg_puts(cg, "\\t", 2); };
        or (c == 13)  { cg_puts(cg, "\\r", 2); };
        or (c != 34 && c != 92 && c != 10 && c != 9 && c != 13) {
            ls_print_str_fd(cg.out_fd, s_ptr + i, 1);
        };
        i = i + 1;
    };
    emit_str(cg, "\"\n", 2);
    return 0;
}

// ============================================================
// S6.4: emit_prologue（照 C 版 emit_prologue）
// 函数序言：push rbp; mov rsp, rbp; sub $frame, rsp; 参数搬栈槽
// ============================================================
ls_bit64 emit_prologue(Codegen *cg, IrBuilder *ib, ls_bit64 fid){
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnv[] = fs.next_vreg;
    ls_bit64 *fnp[] = fs.name_ptr;
    ls_bit64 *fnl[] = fs.name_len;
    ls_bit64 *fnvs[] = fs.vreg_sizes_start;
    ls_bit64 *vs[] = fnvs[fid];

    // 1. 算 max_vreg + 分配栈槽（按 vreg_sizes 累加）
    ls_bit64 max_vreg = fnv[fid];
    ls_bit64 off = 0;
    ls_bit64 i = 0;
    loop (; i <= max_vreg ; ; ;) {
        ls_bit64 *rs[] = cg.ra_slot;
        ls_bit64 *rz[] = cg.ra_size;
        ls_bit64 sz = vs[i];
        or (sz < 8) { sz = 8; };
        off = off + sz;
        rs[i] = 0 - off;
        rz[i] = sz;
        i = i + 1;
    };
    cg.ra_max_vreg = max_vreg;
    cg.ra_frame_size = (off + 15) / 16 * 16;

    // 2. 输出函数序言
    cg_puts(cg, "\n", 1);
    cg_puts(cg, "    .globl _", 12);
    ls_print_str_fd(cg.out_fd, fnp[fid], fnl[fid]);
    cg_puts(cg, "\n", 1);
    cg_puts(cg, "_", 1);
    ls_print_str_fd(cg.out_fd, fnp[fid], fnl[fid]);
    cg_puts(cg, ":\n", 2);
    cg_puts(cg, "    push %rbp", 13);
    cg_puts(cg, "\n", 1);
    cg_puts(cg, "    mov %rsp, %rbp", 18);
    cg_puts(cg, "\n", 1);
    cg_puts(cg, "    sub $", 9);
    ls_print_int_fd(cg.out_fd, cg.ra_frame_size);
    cg_puts(cg, ", %rsp", 6);
    cg_puts(cg, "\n", 1);

    // 3. 参数从物理寄存器搬到栈槽
    ls_bit64 *fnp2[] = fs.n_params;
    ls_bit64 np = fnp2[fid];
    // 先数一下整数参数总数（栈参数偏移要用）
    ls_bit64 n_int_total = 0;
    ls_bit64 pj = 0;
    loop (; pj < np ; ; ;) {
        ls_bit64 *fnvf0[] = fs.vreg_is_float_start;
        ls_bit64 *vf0[] = fnvf0[fid];
        or (vf0[pj] == 0) { n_int_total = n_int_total + 1; };
        pj = pj + 1;
    };
    ls_bit64 int_idx = 0;
    ls_bit64 float_idx = 0;
    ls_bit64 pi = 0;
    loop (; pi < np ; ; ;) {
        ls_bit64 *rs2[] = cg.ra_slot;
        ls_bit64 offp = rs2[pi];
        ls_bit64 *fnvf[] = fs.vreg_is_float_start;
        ls_bit64 *vf[] = fnvf[fid];
        ls_bit64 is_float = vf[pi];
        or (is_float == 1) {
            or (float_idx < 8) {
                cg_puts(cg, "    movq %xmm", 13);
                ls_print_int_fd(cg.out_fd, float_idx);
                cg_puts(cg, ", ", 2);
                ls_print_int_fd(cg.out_fd, offp);
                cg_puts(cg, "(%rbp)\n", 7);
                float_idx = float_idx + 1;
            };
        };
        or (is_float == 0) {
            or (int_idx < 6) {
                cg_puts(cg, "    mov %", 9);
                or (int_idx == 0) { cg_puts(cg, "rdi", 3); };
                or (int_idx == 1) { cg_puts(cg, "rsi", 3); };
                or (int_idx == 2) { cg_puts(cg, "rdx", 3); };
                or (int_idx == 3) { cg_puts(cg, "rcx", 3); };
                or (int_idx == 4) { cg_puts(cg, "r8", 2); };
                or (int_idx == 5) { cg_puts(cg, "r9", 2); };
                cg_puts(cg, ", ", 2);
                ls_print_int_fd(cg.out_fd, offp);
                cg_puts(cg, "(%rbp)\n", 7);
            };
            // 第 7+ 个整数参数：调用方按 param[0..] 顺序 push，
            // 越靠后的参数地址越低。第 6 个（首个栈参数）在 16(%rbp)。
            or (int_idx >= 6) {
                cg_puts(cg, "    mov ", 8);
                ls_print_int_fd(cg.out_fd, 16 + (n_int_total - 1 - int_idx) * 8);
                cg_puts(cg, "(%rbp), %rax\n", 13);
                cg_puts(cg, "    mov %rax, ", 14);
                ls_print_int_fd(cg.out_fd, offp);
                cg_puts(cg, "(%rbp)\n", 7);
            };
            int_idx = int_idx + 1;
        };
        pi = pi + 1;
    };

    return 0;
}


// ============================================================
// S6.4: emit_epilogue（照 C 版 emit_epilogue）
// 函数尾声：leave; ret
// ============================================================
ls_bit64 emit_epilogue(Codegen *cg){
    cg_puts(cg, "    leave\n", 10);
    cg_puts(cg, "    ret", 7);        // 不含 \n
    cg_puts(cg, "\n", 1);                      // 输出 \n
    return 0;
}

// ============================================================
// S6.8: strtod_bits —— 十进制文本 → IEEE 754 double 位模式
//
// 纯整数算法，不依赖 libc strtod（自举版没有 libc）：
//   1. 解析 neg / mant（尾数整数）/ exp10（十进制指数）
//   2. 不变式 value = m * 2^e2，逐步调整得到 m ∈ [2^52, 2^53)
//   3. E = 1023 + e2 + 52
//
// ★ 2026-11-18：原来是「9 个硬编码字面量查表，表外一律返回 0」，
//   任何不在表里的浮点字面量都被编成 0.0 —— 严重缺陷。
//   现替换为与 src/main_ls/main.ls 同源的完整实现，并同步带上：
//     - B 修复：-0 保留符号位
//     - B 修复：次正规数（5e-324 / DBL_MIN 不再归零）
//   仍有已知未修：round-to-nearest（末位可能差 1 ULP）。
// ============================================================
ls_bit64 strtod_bits(ls_bit64 s_ptr, ls_bit64 s_len){
    or (s_len <= 0) { return 0; };

    ls_bit64 i = 0;
    ls_bit64 neg = 0;
    ls_bit64 c0 = ls_char_at(s_ptr, 0);
    or (c0 == 45) { neg = 1; i = 1; };
    or (c0 == 43) { i = 1; };

    ls_bit64 mant = 0;
    ls_bit64 ndig = 0;
    // ⚠️⚠️⚠️ 以下 4 个变量必须是 ls_bit64_symbol（有符号），不要「统一」成 ls_bit64！
    //
    // exp10 会变负（十进制负指数：小数位每消费一位 -1，"1e-3" 再加 -3），
    // m / e2 通过 exp10 的调整循环间接取负，ex 由 e2 推导。
    // 用 ls_bit64（无符号）会让 `exp10 < 0` 恒假 →
    // `loop (; exp10 < 0 ; ;)` 条件退化成 `exp10 != 0` →
    // 循环体 m*2 与 m/10 来回震荡 → 运行时死循环（commit 7971968）。
    //
    // 边界：本修复只覆盖这个函数。ls_bit64 做负数比较的全局隐患仍在，
    // 见 diag_check_cmp_neg（S9.5 防呆）。
    ls_bit64_symbol exp10 = 0;
    ls_bit64 seen_dot = 0;
    ls_bit64 stopped = 0;

    loop (; i < s_len ; ; ;) {
        ls_bit64 c = ls_char_at(s_ptr, i);
        or (c == 46) {
            seen_dot = 1;
            i = i + 1;
        };
        or (c != 46) {
            or (c >= 48 && c <= 57) {
                or (ndig < 18) {
                    mant = mant * 10 + (c - 48);
                    or (ndig > 0 || c != 48) { ndig = ndig + 1; };
                    or (seen_dot == 1) { exp10 = exp10 - 1; };
                    i = i + 1;
                };
                or (ndig >= 18) {
                    or (seen_dot == 0) { exp10 = exp10 + 1; };
                    i = i + 1;
                };
            };
            or (c < 48 || c > 57) {
                stopped = 1;
                i = i + 1000000;
            };
        };
    };
    or (i >= 1000000) { i = i - 1000000; };

    or (stopped == 1) {
        ls_bit64 ce0 = 0;
        or (i < s_len) { ce0 = ls_char_at(s_ptr, i); };
        or (ce0 == 101) { i = i + 1; };
        or (ce0 == 69)  { i = i + 1; };

        ls_bit64 eneg = 0;
        ls_bit64 ce = 0;
        or (i < s_len) { ce = ls_char_at(s_ptr, i); };
        or (ce == 45) { eneg = 1; i = i + 1; };
        or (ce == 43) { i = i + 1; };

        ls_bit64 ev = 0;
        loop (; i < s_len ; ; ;) {
            ls_bit64 ce2 = ls_char_at(s_ptr, i);
            or (ce2 >= 48 && ce2 <= 57) {
                ev = ev * 10 + (ce2 - 48);
                i = i + 1;
            };
            or (ce2 < 48 || ce2 > 57) { i = i + 1000000; };
        };
        or (eneg == 1) { ev = 0 - ev; };
        exp10 = exp10 + ev;
    };

    or (mant == 0) {
        // B 修复：-0 必须保留符号位，否则 "-0" / "-0.0" 会退化成 +0，
        // 打印出来是 "0" 而不是 "-0"，1/x 也给 +inf 而不是 -inf。
        or (neg == 1) {
            ls_bit64 zs = 1;
            zs = zs << 63;
            return zs;
        };
        return 0;
    };

    ls_bit64_symbol m  = mant;
    ls_bit64_symbol e2 = 0;

    loop (; exp10 > 0 ; ; ;) {
        or (m > 922337203685477580) {
            m = m / 2;
            e2 = e2 + 1;
        };
        or (m <= 922337203685477580) {
            m = m * 10;
            exp10 = exp10 - 1;
        };
    };
    loop (; exp10 < 0 ; ; ;) {
        or (m < 4611686018427387904) {
            m = m * 2;
            e2 = e2 - 1;
        };
        or (m >= 4611686018427387904) {
            m = m / 10;
            exp10 = exp10 + 1;
        };
    };
    loop (; m >= 9007199254740992 ; ; ;) {
        m = m / 2;
        e2 = e2 + 1;
    };
    loop (; m < 4503599627370496 ; ; ;) {
        m = m * 2;
        e2 = e2 - 1;
    };

    ls_bit64_symbol ex = 1023 + e2 + 52;
    or (ex <= 0) {
        // B 修复（次正规数）：原来直接 return 0，把 5e-324 / DBL_MIN
        // 这类正常可表示的值全归零。改为右移构造非规格化数。
        //
        // 当前 m ∈ [2^52, 2^53)，即 m = 1.f * 2^52。
        // 目标：value = m * 2^e2 = (1.f * 2^52) * 2^e2。
        // 非规格化数 value = frac * 2^-1074，故 frac = m * 2^(e2+1074)。
        // e2 + 1074 = 1023 + e2 + 52 - 1 = ex - 1  →  frac = m >> (1 - ex)。
        // ex == 0 时 frac = m >> 1：丢弃的位正是 round-to-even 的粘滞位，
        // 只在「浮点字面量精度」这一项上仍是不精确的（见下方 TODO）。
        ls_bit64_symbol sh = 1 - ex;
        or (sh >= 53) { return 0; };   // 太小，真下溢到 0
        // m 是非负的（mant 只由数字累加），转无符号右移才不会被符号位污染
        ls_bit64 mu = m;
        ls_bit64 frac = mu >> sh;
        or (frac == 0) {
            or (neg == 1) {
                ls_bit64 z0 = 1;
                z0 = z0 << 63;
                return z0;
            };
            return 0;
        };
        or (neg == 1) {
            ls_bit64 sx = 1;
            sx = sx << 63;
            frac = frac | sx;
        };
        return frac;
    };
    or (ex >= 2047) { return 0; };

    ls_bit64 frac_2 = m - 4503599627370496;
    ls_bit64 bits = (ex << 52) | frac_2;
    or (neg == 1) {
        ls_bit64 sbit = 1;
        sbit = sbit << 63;
        bits = bits | sbit;
    };
    return bits;
}


// S8.10：vreg 是否无符号（当前函数内查表；越界按有符号）

// ============================================================
// S6.5: emit_inst（照 C 版 emit_inst）
// 单条 IR 指令翻译
// ============================================================
ls_bit64 emit_inst(Codegen *cg, IrBuilder *ib, ls_bit64 inst_idx){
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
    ls_bit64 src1     = src1_arr[inst_idx];
    ls_bit64 src2     = src2_arr[inst_idx];
    ls_bit64 imm      = imm_arr[inst_idx];
    ls_bit64 lbl_ptr  = label_ptr_arr[inst_idx];
    ls_bit64_size lbl_len  = label_len_arr[inst_idx];

    // ===== S6.5a: 10 个基础 op =====
    or (op == IR_NOP) {
        cg_puts(cg, "    nop\n", 8);
        return 0;
    };
    or (op == IR_LABEL) {
        emit_label(cg, imm);
        return 0;
    };
    or (op == IR_JUMP) {
        cg_puts(cg, "    jmp .L_", 11);
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        cg_puts(cg, "_", 1);
        ls_print_int_fd(cg.out_fd, imm);
        cg_puts(cg, "\n", 1);
        return 0;
    };
    or (op == IR_JUMP_IF) {
        load_vreg(cg, 0, src1);   // 0 = RAX
        cg_puts(cg, "    test %rax, %rax\n", 20);
        cg_puts(cg, "    jne .L_", 11);
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        cg_puts(cg, "_", 1);
        ls_print_int_fd(cg.out_fd, imm);
        cg_puts(cg, "\n", 1);
        return 0;
    };
    or (op == IR_JUMP_IF_NOT) {
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    test %rax, %rax\n", 20);
        cg_puts(cg, "    je .L_", 10);
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        cg_puts(cg, "_", 1);
        ls_print_int_fd(cg.out_fd, imm);
        cg_puts(cg, "\n", 1);
        return 0;
    };
    or (op == IR_MOV) {
        // ⚠️ src1 是 ls_bit64（无符号），-1 会变成 0xFFFF...，
        //    "src1 < 0" / "src1 >= 0" 永远判不对！必须用 -1 哨兵显式比较。
        or (src1 != 0 - 1) {
            load_vreg(cg, 0, src1);   // RAX
            store_vreg(cg, dst, 0);
        };
        or (src1 == 0 - 1) {
            // 对齐 C 版：必须用 movq，mov $imm 是 32 位立即数，
            // 负数/大常量会被截断（C 版 codegen_x86_64.c:335 的同一修复）
            cg_puts(cg, "    movq $", 10);
            ls_print_int_fd(cg.out_fd, imm);
            cg_puts(cg, ", %rax\n", 7);
            store_vreg(cg, dst, 0);
        };
        return 0;
    };
    or (op == IR_CONTRACT_CHECK) {
        // 契约守卫（三种契约共用）
        //   src1 == 0 → stderr 打印 "contract violation: <label>\n" → exit(1)
        //   label 语义（与 C 版 / 生产层统一）：
        //     · 调用点契约 @fun(cond)      → 被调函数名（"fun"）
        //     · 返回契约 return @(cond);   → 谓词原文（"(y != 0)"）
        //     · 变量契约 T x = @(cond)(E); → 谓词原文（"(x > 0)"）
        //   ABI：_ls_print_str_fd(fd, buf, len) → rdi=fd, rsi=buf, rdx=len
        // 组装 "contract violation: <label>\n"
        ls_bit64 msg_cap = 20 + lbl_len + 2;
        ls_bit64 msg_buf = ls_alloc(msg_cap);
        ls_bit64 msg_buf_bv = msg_buf;
        mc_lit(msg_buf_bv, "contract violation: ", 20);
        or (lbl_len > 0) {
            ls_bit64 msg_buf_dp = msg_buf;
            ls_bit64 lbl_ptr_sv = lbl_ptr;
            ls_memcpy(msg_buf_dp + 20, lbl_ptr_sv, lbl_len);
        };
        ls_bit64_size msg_len = 20 + lbl_len;
        // 末尾补换行（用 ls_strcat 思路：手工按字节写）
        ls_bit64 nl_buf = ls_alloc(2);
        ls_bit64 nl_buf_bv = nl_buf;
        mc_lit(nl_buf_bv, "\n", 1);
        ls_bit64 msg_buf_dp_2 = msg_buf;
        ls_bit64 nl_buf_sv = nl_buf;
        ls_memcpy(msg_buf_dp_2 + msg_len, nl_buf_sv, 1);
        msg_len = msg_len + 1;
        ls_bit64 msg_buf_dp_1699 = msg_buf;
        ls_bit64 str_id = add_string(cg, msg_buf_dp_1699, msg_len);
        ls_bit64 cc_id = cg.label_counter;
        cg.label_counter = cc_id + 1;

        load_vreg(cg, 0, src1);
        cg_puts(cg, "    test %rax, %rax\n", 20);
        cg_puts(cg, "    jne .Lccok_", 15);
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        cg_puts(cg, "_", 1);
        ls_print_int_fd(cg.out_fd, cc_id);
        cg_puts(cg, "\n", 1);

        // 消息：contract violation: <label>
        cg_puts(cg, "    lea .Lstr_", 14);
        ls_print_int_fd(cg.out_fd, str_id);
        cg_puts(cg, "(%rip), %rsi\n", 13);     // buf
        cg_puts(cg, "    mov $2, %rdi\n", 17);  // fd = stderr
        // len = 20 + label_len + 1（换行）
        cg_puts(cg, "    mov $", 9);
        ls_print_int_fd(cg.out_fd, msg_len);
        cg_puts(cg, ", %rdx\n", 7);
        cg_puts(cg, "    call _ls_print_str_fd\n", 26);
        cg_puts(cg, "    mov $1, %rdi\n", 17);
        cg_puts(cg, "    call _ls_exit\n", 18);

        cg_puts(cg, ".Lccok_", 7);
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        cg_puts(cg, "_", 1);
        ls_print_int_fd(cg.out_fd, cc_id);
        cg_puts(cg, ":\n", 2);
        return 0;
    };

    or (op == IR_PROTOCOL_PRINT) {
        // v3.0 协议打印（--protocol-print）
        //   运行期输出 "[proto] <fname>#<idx> = <value>\n" 到 stderr
        // 前缀常量："[proto] " + fname + "#" + idx + " = "
        ls_bit64 pfx_cap = 8 + lbl_len + 32;
        ls_bit64 pfx_buf = ls_alloc(pfx_cap);
        ls_bit64 pfx_buf_bv = pfx_buf;
        mc_lit(pfx_buf_bv, "[proto] ", 8);
        ls_bit64_size pfx_len = 8;
        or (lbl_len > 0) {
            ls_bit64 pfx_buf_dp = pfx_buf;
            ls_bit64 lbl_ptr_sv_2 = lbl_ptr;
            ls_memcpy(pfx_buf_dp + pfx_len, lbl_ptr_sv_2, lbl_len);
            pfx_len = pfx_len + lbl_len;
        };
        ls_bit64 pfx_buf_bv_2 = pfx_buf;
        mc_lit(pfx_buf_bv_2 + pfx_len, "#", 1);
        pfx_len = pfx_len + 1;
        // 序号十进制
        or (imm == 0) {
            ls_bit64 z0 = ls_alloc(1);
            ls_bit64 z0_bv = z0;
            mc_lit(z0_bv, "0", 1);
            ls_bit64 pfx_buf_dp_2 = pfx_buf;
            ls_bit64 z0_sv = z0;
            ls_memcpy(pfx_buf_dp_2 + pfx_len, z0_sv, 1);
            pfx_len = pfx_len + 1;
        };
        or (imm > 0) {
            ls_bit64 digs[24];
            ls_bit64 nd = 0;
            ls_bit64 tv = imm;
            loop (; tv > 0 ; ; ;) {
                digs[nd] = tv - (tv / 10) * 10;
                tv = tv / 10;
                nd = nd + 1;
            };
            ls_bit64 di = 0;
            loop (; di < nd ; ; ;) {
                ls_bit64 chm = ls_alloc(1);
                ls_bit64 chm_bv = chm;
                mc_lit(chm_bv, "0", 1);
                ls_bit64 chp_bv = chm;
                chp_bv = 48 + digs[nd - 1 - di];
                ls_bit64 pfx_buf_dp_3 = pfx_buf;
                ls_bit64 chm_sv = chm;
                ls_memcpy(pfx_buf_dp_3 + pfx_len, chm_sv, 1);
                pfx_len = pfx_len + 1;
                di = di + 1;
            };
        };
        ls_bit64 pfx_buf_bv_2_1774 = pfx_buf;
        mc_lit(pfx_buf_bv_2_1774 + pfx_len, " = ", 3);
        pfx_len = pfx_len + 3;
        ls_bit64 pfx_buf_dp_1776 = pfx_buf;
        ls_bit64 pp_id = add_string(cg, pfx_buf_dp_1776, pfx_len);

        cg_puts(cg, "    lea .Lstr_", 14);
        ls_print_int_fd(cg.out_fd, pp_id);
        cg_puts(cg, "(%rip), %rsi\n", 13);
        cg_puts(cg, "    mov $2, %rdi\n", 17);
        cg_puts(cg, "    mov $", 9);
        ls_print_int_fd(cg.out_fd, pfx_len);
        cg_puts(cg, ", %rdx\n", 7);
        cg_puts(cg, "    call _ls_print_str_fd\n", 26);

        // 传参值
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    mov %rax, %rsi\n", 19);
        cg_puts(cg, "    mov $2, %rdi\n", 17);
        cg_puts(cg, "    call _ls_print_int_fd\n", 26);

        // 换行
        ls_bit64 nl2m = ls_alloc(2);
        ls_bit64 nl2m_bv = nl2m;
        mc_lit(nl2m_bv, "\n", 1);
        ls_bit64 nl2_id = add_string(cg, nl2m, 1);
        cg_puts(cg, "    lea .Lstr_", 14);
        ls_print_int_fd(cg.out_fd, nl2_id);
        cg_puts(cg, "(%rip), %rsi\n", 13);
        cg_puts(cg, "    mov $2, %rdi\n", 17);
        cg_puts(cg, "    mov $1, %rdx\n", 17);
        cg_puts(cg, "    call _ls_print_str_fd\n", 26);
        return 0;
    };

    or (op == IR_TRUNC) {
        // 显式强转 / 窄类型赋值：按宽度截断并扩展
        //   无符号 → movzbq / movzwq / movl  （零扩展）
        //   有符号 → movsbq / movswq / movslq（符号扩展）
        load_vreg(cg, 0, src1);
        or (imm == 1 && src2 == 1) { cg_puts(cg, "    movsbq %al, %rax\n", 21); };
        or (imm == 1 && src2 != 1) { cg_puts(cg, "    movzbq %al, %rax\n", 21); };
        or (imm == 2 && src2 == 1) { cg_puts(cg, "    movswq %ax, %rax\n", 21); };
        or (imm == 2 && src2 != 1) { cg_puts(cg, "    movzwq %ax, %rax\n", 21); };
        or (imm == 4 && src2 == 1) { cg_puts(cg, "    movslq %eax, %rax\n", 22); };
        or (imm == 4 && src2 != 1) { cg_puts(cg, "    movl %eax, %eax\n", 20); };
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_LOAD) {
        load_vreg(cg, 0, src1);
        or (imm == 1) { cg_puts(cg, "    movzbq (%rax), %rax\n", 24); };
        or (imm == 2) { cg_puts(cg, "    movzwq (%rax), %rax\n", 24); };
        or (imm == 4) { cg_puts(cg, "    movl (%rax), %eax\n", 22); };
        or (imm != 1 && imm != 2 && imm != 4) {
            cg_puts(cg, "    mov (%rax), %rax\n", 21);
        };
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_STORE) {
        load_vreg(cg, 0, dst);
        load_vreg(cg, 1, src1);
        or (imm == 1) { cg_puts(cg, "    movb %cl, (%rax)\n", 21); };
        or (imm == 2) { cg_puts(cg, "    movw %cx, (%rax)\n", 21); };
        or (imm == 4) { cg_puts(cg, "    movl %ecx, (%rax)\n", 22); };
        or (imm != 1 && imm != 2 && imm != 4) {
            cg_puts(cg, "    mov %rcx, (%rax)\n", 21);
        };
        return 0;
    };
    or (op == IR_ADD) {
        load_vreg(cg, 0, src1);   // RAX
        or (src2 != 0 - 1) {
            load_vreg(cg, 1, src2);   // RCX
            cg_puts(cg, "    add %rcx, %rax\n", 19);
        };
        or (src2 == 0 - 1) {
            cg_puts(cg, "    add $", 9);
            ls_print_int_fd(cg.out_fd, imm);
            cg_puts(cg, ", %rax\n", 7);
        };
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_ADDR) {
        ls_bit64 *rs[] = cg.ra_slot;
        ls_bit64 *rz[] = cg.ra_size;
        ls_bit64 off = rs[src1];
        ls_bit64 size = rz[src1];
        ls_bit64 base = off;
        cg_puts(cg, "    lea ", 8);
        ls_print_int_fd(cg.out_fd, base);
        cg_puts(cg, "(%rbp), %rax", 12);
        cg_puts(cg, "\n", 1);
        store_vreg(cg, dst, 0);
        return 0;
    };

    or (op == IR_GLOBAL) {
        // ★ 2026-11-19：取全局变量地址 → lea <sym>(%rip), %rax
        //   label_ptr/label_len 里放的是汇编符号名 "__ls_g_<name>"
        cg_puts(cg, "    lea ", 8);
        or (lbl_ptr != 0) { ls_print_str_fd(cg.out_fd, lbl_ptr, lbl_len); };
        cg_puts(cg, "(%rip), %rax\n", 13);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_I2F) {
        // ★ 2026-11-19：整数 → 浮点（cvtsi2sdq）
        //   浮点 vreg 走 xmm 槽（store_vreg 传 xmm 寄存器号 0 + 浮点标记），
        //   这里直接按 C 版做法：cvtsi2sdq → movsd 到 vreg 槽
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    cvtsi2sdq %rax, %xmm0\n", 26);
        store_vreg(cg, dst, 0);
        return 0;
    };

    or (op == IR_SUB) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        cg_puts(cg, "    sub %rcx, %rax\n", 19);
        store_vreg(cg, dst, 0);
        return 0;
    };    or (op == IR_MUL) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        cg_puts(cg, "    imul %rcx, %rax\n", 20);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_RET) {
        or (src1 != 0 - 1) {
            load_vreg(cg, 0, src1);   // RAX
            // 浮点返回值：rax → xmm0
            ls_bit64 is_f = vreg_get_float(ib, cg.current_fn_idx, src1);
            or (is_f == 1) {
                cg_puts(cg, "    movq %rax, %xmm0\n", 21);
            };
        };
        emit_epilogue(cg);
        return 0;
    };

    // ===== S6.5b: DIV / MOD / NEG =====
    // S8.10：左操作数无符号 → xorl %edx（零扩展）+ div；否则 cqo + idiv
    or (op == IR_DIV) {
        load_vreg(cg, 0, src1);   // RAX
        load_vreg(cg, 1, src2);   // RCX
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 1) {
            cg_puts(cg, "    xorl %edx, %edx\n", 20);
            cg_puts(cg, "    div %rcx\n", 13);
        };
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 0) {
            cg_puts(cg, "    cqo\n", 8);
            cg_puts(cg, "    idiv %rcx\n", 14);
        };
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_MOD) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 1) {
            cg_puts(cg, "    xorl %edx, %edx\n", 20);
            cg_puts(cg, "    div %rcx\n", 13);
        };
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 0) {
            cg_puts(cg, "    cqo\n", 8);
            cg_puts(cg, "    idiv %rcx\n", 14);
        };
        store_vreg(cg, dst, 2);   // RDX
        return 0;
    };
    or (op == IR_NEG) {
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    neg %rax\n", 13);
        store_vreg(cg, dst, 0);
        return 0;
    };

    // ===== S6.5b: AND / OR / XOR / NOT / SHL / SHR =====
    or (op == IR_AND) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        cg_puts(cg, "    and %rcx, %rax\n", 19);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_OR) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        cg_puts(cg, "    or %rcx, %rax\n", 18);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_XOR) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        cg_puts(cg, "    xor %rcx, %rax\n", 19);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_NOT) {
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    not %rax\n", 13);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_SHL) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        cg_puts(cg, "    shl %cl, %rax\n", 18);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_SHR) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 1) {
            cg_puts(cg, "    shr %cl, %rax\n", 18);
        };
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 0) {
            cg_puts(cg, "    sar %cl, %rax\n", 18);
        };
        store_vreg(cg, dst, 0);
        return 0;
    };

    // ===== S6.5b: 比较（CMP_EQ / CMP_NE / CMP_LT / CMP_GT / CMP_LE / CMP_GE）=====
    or (op == IR_CMP_EQ) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        cg_puts(cg, "    cmp %rcx, %rax\n", 19);
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
        cg_puts(cg, "    sete %cl\n", 13);
        cg_puts(cg, "    movzbq %cl, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_NE) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        cg_puts(cg, "    cmp %rcx, %rax\n", 19);
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
        cg_puts(cg, "    setne %cl\n", 14);
        cg_puts(cg, "    movzbq %cl, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_LT) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        cg_puts(cg, "    cmp %rcx, %rax\n", 19);
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 1) {
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
            cg_puts(cg, "    setb %cl\n", 13);
        };
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 0) {
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
            cg_puts(cg, "    setl %cl\n", 13);
        };
        cg_puts(cg, "    movzbq %cl, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_GT) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        cg_puts(cg, "    cmp %rcx, %rax\n", 19);
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 1) {
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
            cg_puts(cg, "    seta %cl\n", 13);
        };
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 0) {
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
            cg_puts(cg, "    setg %cl\n", 13);
        };
        cg_puts(cg, "    movzbq %cl, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_LE) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        cg_puts(cg, "    cmp %rcx, %rax\n", 19);
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 1) {
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
            cg_puts(cg, "    setbe %cl\n", 14);
        };
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 0) {
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
            cg_puts(cg, "    setle %cl\n", 14);
        };
        cg_puts(cg, "    movzbq %cl, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_GE) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        cg_puts(cg, "    cmp %rcx, %rax\n", 19);
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 1) {
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
            cg_puts(cg, "    setae %cl\n", 14);
        };
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 0) {
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
            cg_puts(cg, "    setge %cl\n", 14);
        };
        cg_puts(cg, "    movzbq %cl, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };
    // ===== S6.5b: 函数 =====
    or (op == IR_PARAM) {
        ls_bit64 idx = imm;
        // 判断浮点参数：用 vreg_is_float（C 版靠 inst->label == "f"，自举版靠 vreg_is_float）
        ls_bit64 is_f_2 = vreg_get_float(ib, cg.current_fn_idx, src1);
        or (is_f_2 == 1) {
            // 浮点参数走 xmm0-xmm7
            or (idx < 8) {
                load_vreg(cg, 0, src1);   // RAX
                cg_puts(cg, "    movq %rax, %xmm", 19);
                ls_print_int_fd(cg.out_fd, idx);
                cg_puts(cg, "\n", 1);
            };
            return 0;
        };
        // 整数参数
        or (idx == 0) { load_vreg(cg, 7, src1); };   // rdi = 7
        or (idx == 1) { load_vreg(cg, 6, src1); };   // rsi = 6
        or (idx == 2) { load_vreg(cg, 2, src1); };   // rdx = 2
        or (idx == 3) { load_vreg(cg, 1, src1); };   // rcx = 1
        or (idx == 4) { load_vreg(cg, 8, src1); };   // r8 = 8
        or (idx == 5) { load_vreg(cg, 9, src1); };   // r9 = 9
        // 6+ 栈传参（SysV）：对齐 C 版 emit_inst(IR_PARAM) —— 值装 rax 后 push。
        // 调用方按 idx 递增顺序 push（idx6 先，idx7 后），callee 读 16/24(%rbp)。
        or (idx >= 6) {
            load_vreg(cg, 0, src1);                  // rax = 值
            cg_puts(cg, "    push %rax\n", 14);
        };
        return 0;
    };
    or (op == IR_CALL) {
        cg_puts(cg, "    call _", 10);
        or (lbl_ptr != 0) {
            ls_print_str_fd(cg.out_fd, lbl_ptr, lbl_len);
        };
        cg_puts(cg, "\n", 1);
        or (dst != 0 - 1) {
            // 浮点返回值：xmm0 → rax
            ls_bit64 is_f_3 = vreg_get_float(ib, cg.current_fn_idx, dst);
            or (is_f_3 == 1) {
                cg_puts(cg, "    movq %xmm0, %rax\n", 21);
            };
            store_vreg(cg, dst, 0);
        };
        return 0;
    };

    // ===== S6.8a: 浮点算术 / 比较 =====
        // ===== S6.8a: 浮点算术 / 比较 =====
    or (op == IR_MOV_F) {
        or (lbl_ptr != 0) {
            ls_bit64 bits = strtod_bits(lbl_ptr, lbl_len);
            cg_puts(cg, "    movabs $", 12);            // 12（不是 13）
            ls_print_int_fd(cg.out_fd, bits);
            cg_puts(cg, ", %rax\n", 7);
            store_vreg(cg, dst, 0);
        };
        or (lbl_ptr == 0 && src1 >= 0) {
            load_vreg(cg, 0, src1);
            store_vreg(cg, dst, 0);
        };
        return 0;
    };
    or (op == IR_ADD_F) {
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    movq %rax, %xmm0\n", 21);
        load_vreg(cg, 0, src2);
        cg_puts(cg, "    movq %rax, %xmm1\n", 21);
        cg_puts(cg, "    addsd %xmm1, %xmm0\n", 23);
        cg_puts(cg, "    movq %xmm0, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_SUB_F) {
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    movq %rax, %xmm0\n", 21);
        load_vreg(cg, 0, src2);
        cg_puts(cg, "    movq %rax, %xmm1\n", 21);
        cg_puts(cg, "    subsd %xmm1, %xmm0\n", 23);
        cg_puts(cg, "    movq %xmm0, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_MUL_F) {
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    movq %rax, %xmm0\n", 21);
        load_vreg(cg, 0, src2);
        cg_puts(cg, "    movq %rax, %xmm1\n", 21);
        cg_puts(cg, "    mulsd %xmm1, %xmm0\n", 23);
        cg_puts(cg, "    movq %xmm0, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_DIV_F) {
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    movq %rax, %xmm0\n", 21);
        load_vreg(cg, 0, src2);
        cg_puts(cg, "    movq %rax, %xmm1\n", 21);
        cg_puts(cg, "    divsd %xmm1, %xmm0\n", 23);
        cg_puts(cg, "    movq %xmm0, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_F2I) {
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    movq %rax, %xmm0\n", 21);
        cg_puts(cg, "    cvttsd2si %xmm0, %rax\n", 26);   // 26（不是 25）
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_EQ_F) {
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    movq %rax, %xmm0\n", 21);
        load_vreg(cg, 0, src2);
        cg_puts(cg, "    movq %rax, %xmm1\n", 21);
        cg_puts(cg, "    ucomisd %xmm1, %xmm0\n", 25);    // 25（不是 23）
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
        cg_puts(cg, "    sete %cl\n", 13);
        cg_puts(cg, "    movzbq %cl, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_NE_F) {
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    movq %rax, %xmm0\n", 21);
        load_vreg(cg, 0, src2);
        cg_puts(cg, "    movq %rax, %xmm1\n", 21);
        cg_puts(cg, "    ucomisd %xmm1, %xmm0\n", 25);
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
        cg_puts(cg, "    setne %cl\n", 14);
        cg_puts(cg, "    movzbq %cl, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_LT_F) {
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    movq %rax, %xmm0\n", 21);
        load_vreg(cg, 0, src2);
        cg_puts(cg, "    movq %rax, %xmm1\n", 21);
        cg_puts(cg, "    ucomisd %xmm1, %xmm0\n", 25);
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
        cg_puts(cg, "    setb %cl\n", 13);
        cg_puts(cg, "    movzbq %cl, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_GT_F) {
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    movq %rax, %xmm0\n", 21);
        load_vreg(cg, 0, src2);
        cg_puts(cg, "    movq %rax, %xmm1\n", 21);
        cg_puts(cg, "    ucomisd %xmm1, %xmm0\n", 25);
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
        cg_puts(cg, "    seta %cl\n", 13);
        cg_puts(cg, "    movzbq %cl, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_LE_F) {
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    movq %rax, %xmm0\n", 21);
        load_vreg(cg, 0, src2);
        cg_puts(cg, "    movq %rax, %xmm1\n", 21);
        cg_puts(cg, "    ucomisd %xmm1, %xmm0\n", 25);
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
        cg_puts(cg, "    setbe %cl\n", 14);
        cg_puts(cg, "    movzbq %cl, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_GE_F) {
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    movq %rax, %xmm0\n", 21);
        load_vreg(cg, 0, src2);
        cg_puts(cg, "    movq %rax, %xmm1\n", 21);
        cg_puts(cg, "    ucomisd %xmm1, %xmm0\n", 25);
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
        cg_puts(cg, "    setae %cl\n", 14);
        cg_puts(cg, "    movzbq %cl, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };

    or (op == IR_STR) {
        ls_bit64 str_id_2 = add_string(cg, lbl_ptr, lbl_len);
        cg_puts(cg, "    lea .Lstr_", 14);
        ls_print_int_fd(cg.out_fd, str_id_2);
        cg_puts(cg, "(%rip), %rax\n", 13);
        store_vreg(cg, dst, 0);
        return 0;
    };

    // COPY_N（struct 按值拷贝）：*dst 块 <- *src1，共 imm 字节（8 的倍数）。
    // dst 是本地块，块首地址 = ra_slot[dst]（与 IR_ADDR 同算法）；
    // src1 是持有源指针的值槽，先 load 出指针。按 8 字节块循环拷贝。
    or (op == IR_COPY_N) {
        ls_bit64 *cs[] = cg.ra_slot;
        ls_bit64 cdoff = cs[dst];
        cg_puts(cg, "    lea ", 8);
        ls_print_int_fd(cg.out_fd, cdoff);
        cg_puts(cg, "(%rbp), %r10\n", 13);
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    mov $", 9);
        ls_print_int_fd(cg.out_fd, imm);
        cg_puts(cg, ", %rcx\n", 7);
        ls_bit64 cp_id = cg.label_counter;
        cg.label_counter = cp_id + 1;
        cg_puts(cg, ".Lcp_", 5);
        ls_print_int_fd(cg.out_fd, cp_id);
        cg_puts(cg, ":\n", 2);
        cg_puts(cg, "    mov (%rax), %r11\n", 21);
        cg_puts(cg, "    mov %r11, (%r10)\n", 21);
        cg_puts(cg, "    add $8, %rax\n", 17);
        cg_puts(cg, "    add $8, %r10\n", 17);
        cg_puts(cg, "    sub $8, %rcx\n", 17);
        cg_puts(cg, "    jnz .Lcp_", 13);
        ls_print_int_fd(cg.out_fd, cp_id);
        cg_puts(cg, "\n", 1);
        return 0;
    };

    // S8.11：switch 分派区的指令由 emit_switch_block 整段消费，
    // 万一漏到这里（不该发生）也只吞掉，不产生 "# unknown op"
    or (op == IR_SWITCH) { return 0; };
    or (op == IR_CASE) { return 0; };
    or (op == IR_DEFAULT) { return 0; };
    or (op == IR_END_SWITCH) { return 0; };

    // 兜底
    cg_puts(cg, "    # unknown op\n", 17);

    // S6.5b 补其他 33 个 op


    return 0;
}

// ============================================================
// S6.6: ls_codegen_func / ls_codegen_module
// ============================================================
ls_bit64 ls_codegen_func(Codegen *cg, IrBuilder *ib, ls_bit64 fid){
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnp[] = fs.name_ptr;
    ls_bit64 *fnl[] = fs.name_len;
    ls_bit64 *fnh[] = fs.head;

    cg.current_func_ptr = fnp[fid];
    cg.current_func_len = fnl[fid];
    cg.current_fn_idx = fid;

    emit_comment(cg, fnp[fid], fnl[fid]);
    emit_prologue(cg, ib, fid);

    IrInstSoA *is = ib.insts;
    ls_bit64 *next_arr[] = is.next;
    ls_bit64 *iop[] = is.op;
    ls_bit64 cur = fnh[fid];
    // 死代码跳过（对齐 C 版 inst_is_unreachable）：
    // prev 是 IR_JUMP / IR_RET 之后的非 LABEL 指令一律不发射。
    // LABEL 必须照常发射（定义跳转落点），并且要清除「不可达」状态。
    ls_bit64 prev_op = 0 - 1;
    loop (; cur != 0 ; ; ;) {
        /* S8.11：SWITCH 块整段消费，跳到 END_SWITCH 之后 */
        or (iop[cur] == IR_SWITCH) {
            cur = emit_switch_block(cg, ib, cur);
            prev_op = (ls_bit64)IR_END_SWITCH;
        };
        or (iop[cur] != IR_SWITCH) {
            ls_bit64 skip = 0;
            or (iop[cur] != IR_LABEL) {
                or (prev_op == IR_JUMP) { skip = 1; };
                or (prev_op == IR_RET)  { skip = 1; };
            };
            or (skip == 0) {
                emit_inst(cg, ib, cur);
                or (iop[cur] == IR_LABEL) { prev_op = 0 - 1; };
                or (iop[cur] != IR_LABEL) { prev_op = iop[cur]; };
            };
            cur = next_arr[cur];
        };
    };

    // 兜底：函数体最后一条不是 RET 时补一个默认 return 0（对齐 C 版）
    ls_bit64 tail_op = 0 - 1;
    ls_bit64 *ftl[] = fs.tail;
    or (ftl[fid] != 0) {
        ls_bit64 *iop_2[] = is.op;
        tail_op = iop_2[ftl[fid]];
    };
    or (tail_op != IR_RET) {
        cg_puts(cg, "    mov $0, %rax\n", 17);
        cg_puts(cg, "    leave\n", 10);
        cg_puts(cg, "    ret\n", 8);
    };

    return 0;
}

ls_bit64 ls_codegen_module(Codegen *cg, IrBuilder *ib, ls_bit64 mid){
    cg_puts(cg, "    .text\n", 10);
    
    IrModuleSoA *ms = ib.modules;
    ls_bit64 *mfs[] = ms.funcs_start;
    ls_bit64 *mfc[] = ms.funcs_count;
    ls_bit64 start = mfs[mid];
    ls_bit64 cnt = mfc[mid];
    IrFuncSoA *fs = ib.funcs;      
    ls_bit64 *fnp[] = fs.name_ptr; 
    ls_bit64 *fnl[] = fs.name_len;

    ls_bit64 i = 0;
    loop (; i < cnt ; ; ;) {
        ls_bit64 fid = start + i;
        ls_codegen_func(cg, ib, fid);
        i = i + 1;
    };

    // 字符串常量
    or (cg.n_strings > 0) {
        cg_puts(cg, "\n    .section __TEXT,__cstring,cstring_literals\n", 48);
        ls_bit64 si = 0;
        ls_bit64 *sp[] = cg.str_ptr;
        ls_bit64 *sl[] = cg.str_len;
        loop (; si < cg.n_strings ; ; ;) {
            cg_puts(cg, ".Lstr_", 6);
            ls_print_int_fd(cg.out_fd, si);
            cg_puts(cg, ":\n", 2);
            cg_puts(cg, "    .asciz \"", 12);
            ls_bit64 sj = 0;
            ls_bit64 sptr = sp[si];
            ls_bit64 slen = sl[si];
            loop (; sj < slen ; ; ;) {
                ls_bit64 c = ls_char_at(sptr, sj);
                or (c == 34)  { emit_str(cg, "\\\"", 2); };
                or (c == 92)  { cg_puts(cg, "\\\\", 2); };
                or (c == 10)  { cg_puts(cg, "\\n", 2); };
                or (c == 9)   { cg_puts(cg, "\\t", 2); };
                or (c == 13)  { cg_puts(cg, "\\r", 2); };
                or (c != 34 && c != 92 && c != 10 && c != 9 && c != 13) {
                    ls_print_str_fd(cg.out_fd, sptr + sj, 1);
                };
                sj = sj + 1;
            };
            emit_str(cg, "\"\n", 2);
            si = si + 1;
        };
    };

    // .proof 段（契约证明 v2）
    ls_bit64 has_proof = 0;
    ls_bit64 fi2 = 0;
    loop (; fi2 < cnt ; ; ;) {
        ls_bit64 fid2 = start + fi2;
        ls_bit64 *fnc[] = fs.n_contracts;
        or (fnc[fid2] > 0) { has_proof = 1; };
        fi2 = fi2 + 1;
    };
    or (has_proof == 1) {
        cg_puts(cg, "\n    .section __TEXT,__proof\n", 29);
        emit_str(cg, "    .ascii \"LSPROOF1\"\n", 22);
        cg_puts(cg, "    .long 1\n", 12);
        // 总契约数
        ls_bit64 total = 0;
        fi2 = 0;
        loop (; fi2 < cnt ; ; ;) {
            ls_bit64 fid2_2 = start + fi2;
            ls_bit64 *fnc2[] = fs.n_contracts;
            total = total + fnc2[fid2_2];
            fi2 = fi2 + 1;
        };
        cg_puts(cg, "    .long ", 10);
        ls_print_int_fd(cg.out_fd, total);
        cg_puts(cg, "\n", 1);
        // 每个契约
        fi2 = 0;
        loop (; fi2 < cnt ; ; ;) {
            ls_bit64 fid2_3 = start + fi2;
            // 契约数
            ls_bit64 *fnc3[] = fs.n_contracts;
            ls_bit64 nc = fnc3[fid2_3];
            // 契约块
            ls_bit64 *fncs[] = fs.contracts_start;
            ls_bit64 cbase = fncs[fid2_3];
            // 函数名
            ls_bit64 fname_ptr = fnp[fid2_3];
            ls_bit64_size fname_len = fnl[fid2_3];
            // 函数签名哈希
            ls_bit64 *fnsh[] = fs.func_sig_hash;
            ls_bit64 fsh = fnsh[fid2_3];
            ls_bit64 ci = 0;
            loop (; ci < nc ; ; ;) {
                // 契约结构：type / cond_text / msg / cond_hash / contract_hash / func_sig_hash
                // 每个契约 8 个 ls_bit64（64 字节）
                ls_bit64 *cb[] = cbase;
                ls_bit64 ctype = cb[ci * 8 + 0];
                ls_bit64 ccond_ptr = cb[ci * 8 + 1];
                ls_bit64_size ccond_len = cb[ci * 8 + 2];
                ls_bit64 cmsg_ptr = cb[ci * 8 + 3];
                ls_bit64_size cmsg_len = cb[ci * 8 + 4];
                ls_bit64 ccond_hash = cb[ci * 8 + 5];
                ls_bit64 ccontract_hash = cb[ci * 8 + 6];
                // 函数名
                cg_puts(cg, "    .short ", 11);
                ls_print_int_fd(cg.out_fd, fname_len);
                cg_puts(cg, "\n", 1);
                cg_puts(cg, "    .ascii \"", 12);
                ls_bit64 fni = 0;
                loop (; fni < fname_len ; ; ;) {
                    ls_print_str_fd(cg.out_fd, fname_ptr + fni, 1);
                    fni = fni + 1;
                };
                emit_str(cg, "\"\n", 2);
                // func_sig_hash
                cg_puts(cg, "    .quad ", 10);
                ls_print_uint(fsh);
                cg_puts(cg, "\n", 1);
                // contract_hash
                cg_puts(cg, "    .quad ", 10);
                ls_print_uint(ccontract_hash);
                cg_puts(cg, "\n", 1);
                // type
                cg_puts(cg, "    .byte ", 10);
                or (ctype == 0) { ls_print_int_fd(cg.out_fd, 5); };  // guard 5
                or (ctype == 1) { ls_print_int_fd(cg.out_fd, 6); };  // ensure 6
                cg_puts(cg, "\n", 1);
                cg_puts(cg, "    .ascii \"", 12);
                or (ctype == 0) { cg_puts(cg, "guard", 5); };
                or (ctype == 1) { cg_puts(cg, "ensure", 6); };
                emit_str(cg, "\"\n", 2);
                // cond_text
                cg_puts(cg, "    .short ", 11);
                ls_print_int_fd(cg.out_fd, ccond_len);
                cg_puts(cg, "\n", 1);
                cg_puts(cg, "    .ascii \"", 12);
                ls_bit64 cti = 0;
                loop (; cti < ccond_len ; ; ;) {
                    ls_print_str_fd(cg.out_fd, ccond_ptr + cti, 1);
                    cti = cti + 1;
                };
                emit_str(cg, "\"\n", 2);
                // cond_hash
                cg_puts(cg, "    .quad ", 10);
                ls_print_uint(ccond_hash);
                cg_puts(cg, "\n", 1);
                // msg
                cg_puts(cg, "    .short ", 11);
                ls_print_int_fd(cg.out_fd, cmsg_len);
                cg_puts(cg, "\n", 1);
                cg_puts(cg, "    .ascii \"", 12);
                // ⚠️ 特别点 1：cmsg_ptr == 0 时不能 ls_print_str
                or (cmsg_ptr != 0) {
                    ls_bit64 mi = 0;
                    loop (; mi < cmsg_len ; ; ;) {
                        ls_print_str_fd(cg.out_fd, cmsg_ptr + mi, 1);
                        mi = mi + 1;
                    };
                };
                emit_str(cg, "\"\n", 2);
                ci = ci + 1;
            };
            fi2 = fi2 + 1;
        };
        emit_str(cg, "    .ascii \"LSPROOFE\"\n", 22);
    };

    return 0;
}

// ============================================================
// S6.8: ls_codegen_all —— 遍历所有 module（照 C 版 ls_codegen_module）
// 和 ls_codegen_module 的区别：
//   - ls_codegen_module：只处理 mid 一个 module（--emit-asm 单文件时用）
//   - ls_codegen_all：处理 ib 所有 module（--emit-asm 多文件时用）
// 语义和 C 版 ls_codegen_module(cg, funcs, n_funcs) 完全对齐
// ============================================================
open ls_bit64 ls_codegen_all(Codegen *cg, IrBuilder *ib){
    cg_puts(cg, "    .text\n", 10);

    // ★ 2026-12-08：先在 .bss 里为每个模块级变量留 8 字节槽位
    //   符号名 __ls_g_<name>，IR_GLOBAL 用 lea __ls_g_<name>(%rip) 取地址
    //   gvar 表由 ir.ls 维护（ib.gvar_* / n_gvars），这里只负责发 .bss 段。
    or (ib.n_gvars > 0) {
        cg_puts(cg, "\n    .section __DATA,__bss\n", 27);
        cg_puts(cg, "    .p2align 3\n", 15);
        ls_bit64 *gnp[] = ib.gvar_name_ptr;
        ls_bit64 *gnl[] = ib.gvar_name_len;
        ls_bit64 gi = 0;
        loop (; gi < ib.n_gvars ; ; ;) {
            ls_bit64 nm_ptr = gnp[gi];
            ls_bit64_size nm_len = gnl[gi];
            ls_bit64 symb = ls_alloc(nm_len + 8);
            ls_bit64 sl2 = gvar_sym_name(nm_ptr, nm_len, symb);
            cg_puts(cg, "    ", 4);
            ls_print_str_fd(cg.out_fd, symb, sl2);
            cg_puts(cg, ":\n", 2);
            cg_puts(cg, "    .zero 8\n", 12);
            gi = gi + 1;
        };
        // 切回 .text：否则函数体会被汇编进 __bss
        cg_puts(cg, "\n    .text\n", 11);
    };

    IrModuleSoA *ms = ib.modules;
    ls_bit64 *mfs[] = ms.funcs_start;
    ls_bit64 *mfc[] = ms.funcs_count;
    ls_bit64 nm = ms.n_modules;
    IrFuncSoA *fs = ib.funcs;

    // 1. 遍历所有 module 的所有 func
    ls_bit64 m = 0;
    loop (; m < nm ; ; ;) {
        ls_bit64 start = mfs[m];
        ls_bit64 cnt = mfc[m];
        ls_bit64 i = 0;
        loop (; i < cnt ; ; ;) {
            ls_codegen_func(cg, ib, start + i);
            i = i + 1;
        };
        m = m + 1;
    };

    // 2. 字符串常量表（和 ls_codegen_module 一样，但需要收集所有 func 的 str）
    // 注意：字符串常量在 cg.str_* 里，跨函数共享（ls_codegen_func 里 add_string）
    or (cg.n_strings > 0) {
        cg_puts(cg, "\n    .section __TEXT,__cstring,cstring_literals\n", 48);
        ls_bit64 si = 0;
        ls_bit64 *sp[] = cg.str_ptr;
        ls_bit64 *sl[] = cg.str_len;
        loop (; si < cg.n_strings ; ; ;) {
            cg_puts(cg, ".Lstr_", 6);
            ls_print_int_fd(cg.out_fd, si);
            cg_puts(cg, ":\n", 2);
            cg_puts(cg, "    .asciz \"", 12);
            ls_bit64 sj = 0;
            ls_bit64 sptr = sp[si];
            ls_bit64 slen = sl[si];
            loop (; sj < slen ; ; ;) {
                ls_bit64 c = ls_char_at(sptr, sj);
                or (c == 34)  { emit_str(cg, "\\\"", 2); };
                or (c == 92)  { cg_puts(cg, "\\\\", 2); };
                or (c == 10)  { cg_puts(cg, "\\n", 2); };
                or (c == 9)   { cg_puts(cg, "\\t", 2); };
                or (c == 13)  { cg_puts(cg, "\\r", 2); };
                or (c != 34 && c != 92 && c != 10 && c != 9 && c != 13) {
                    ls_print_str_fd(cg.out_fd, sptr + sj, 1);
                };
                sj = sj + 1;
            };
            emit_str(cg, "\"\n", 2);
            si = si + 1;
        };
    };

    // 3. .proof 段（遍历所有 module 的所有 func）
    ls_bit64 has_proof = 0;
    m = 0;
    loop (; m < nm ; ; ;) {
        ls_bit64 start_2 = mfs[m];
        ls_bit64 cnt_2 = mfc[m];
        ls_bit64 fi = 0;
        loop (; fi < cnt_2 ; ; ;) {
            ls_bit64 fid2 = start_2 + fi;
            ls_bit64 *fnc[] = fs.n_contracts;
            or (fnc[fid2] > 0) { has_proof = 1; };
            fi = fi + 1;
        };
        m = m + 1;
    };

    or (has_proof == 1) {
        cg_puts(cg, "\n    .section __TEXT,__proof\n", 29);
        emit_str(cg, "    .ascii \"LSPROOF1\"\n", 22);
        cg_puts(cg, "    .long 1\n", 12);

        // 总契约数
        ls_bit64 total = 0;
        m = 0;
        loop (; m < nm ; ; ;) {
            ls_bit64 start_3 = mfs[m];
            ls_bit64 cnt_3 = mfc[m];
            ls_bit64 fi_2 = 0;
            loop (; fi_2 < cnt_3 ; ; ;) {
                ls_bit64 fid2_2 = start_3 + fi_2;
                ls_bit64 *fnc2[] = fs.n_contracts;
                total = total + fnc2[fid2_2];
                fi_2 = fi_2 + 1;
            };
            m = m + 1;
        };
        cg_puts(cg, "    .long ", 10);
        ls_print_int_fd(cg.out_fd, total);
        cg_puts(cg, "\n", 1);

        // 每个 func 的每个契约
        ls_bit64 *fnp[] = fs.name_ptr;
        ls_bit64 *fnl[] = fs.name_len;
        ls_bit64 *fnsh[] = fs.func_sig_hash;
        ls_bit64 *fncs[] = fs.contracts_start;

        m = 0;
        loop (; m < nm ; ; ;) {
            ls_bit64 start_4 = mfs[m];
            ls_bit64 cnt_4 = mfc[m];
            ls_bit64 fi2 = 0;
            loop (; fi2 < cnt_4 ; ; ;) {
                ls_bit64 fid2_3 = start_4 + fi2;
                ls_bit64 *fnc3[] = fs.n_contracts;
                ls_bit64 nc = fnc3[fid2_3];
                ls_bit64 cbase = fncs[fid2_3];
                ls_bit64 fname_ptr = fnp[fid2_3];
                ls_bit64_size fname_len = fnl[fid2_3];
                ls_bit64 fsh = fnsh[fid2_3];
                ls_bit64 ci = 0;
                loop (; ci < nc ; ; ;) {
                    ls_bit64 *cb[] = cbase;
                    ls_bit64 ctype = cb[ci * 8 + 0];
                    ls_bit64 ccond_ptr = cb[ci * 8 + 1];
                    ls_bit64_size ccond_len = cb[ci * 8 + 2];
                    ls_bit64 cmsg_ptr = cb[ci * 8 + 3];
                    ls_bit64_size cmsg_len = cb[ci * 8 + 4];
                    ls_bit64 ccond_hash = cb[ci * 8 + 5];
                    ls_bit64 ccontract_hash = cb[ci * 8 + 6];
                    ls_bit64 cfsh = cb[ci * 8 + 7];

                    cg_puts(cg, "    .short ", 11);
                    ls_print_int_fd(cg.out_fd, fname_len);
                    cg_puts(cg, "\n", 1);
                    cg_puts(cg, "    .ascii \"", 12);
                    ls_bit64 fni = 0;
                    loop (; fni < fname_len ; ; ;) {
                        ls_print_str_fd(cg.out_fd, fname_ptr + fni, 1);
                        fni = fni + 1;
                    };
                    emit_str(cg, "\"\n", 2);

                    cg_puts(cg, "    .quad ", 10);
                    ls_print_uint(cfsh);
                    cg_puts(cg, "\n", 1);

                    cg_puts(cg, "    .quad ", 10);
                    ls_print_uint(ccontract_hash);
                    cg_puts(cg, "\n", 1);

                    cg_puts(cg, "    .byte ", 10);
                    or (ctype == 0) { ls_print_int_fd(cg.out_fd, 5); };
                    or (ctype == 1) { ls_print_int_fd(cg.out_fd, 6); };
                    cg_puts(cg, "\n", 1);
                    cg_puts(cg, "    .ascii \"", 12);
                    or (ctype == 0) { cg_puts(cg, "guard", 5); };
                    or (ctype == 1) { cg_puts(cg, "ensure", 6); };
                    emit_str(cg, "\"\n", 2);

                    cg_puts(cg, "    .short ", 11);
                    ls_print_int_fd(cg.out_fd, ccond_len);
                    cg_puts(cg, "\n", 1);
                    cg_puts(cg, "    .ascii \"", 12);
                    ls_bit64 cti = 0;
                    loop (; cti < ccond_len ; ; ;) {
                        ls_print_str_fd(cg.out_fd, ccond_ptr + cti, 1);
                        cti = cti + 1;
                    };
                    emit_str(cg, "\"\n", 2);

                    cg_puts(cg, "    .quad ", 10);
                    ls_print_uint(ccond_hash);
                    cg_puts(cg, "\n", 1);

                    cg_puts(cg, "    .short ", 11);
                    ls_print_int_fd(cg.out_fd, cmsg_len);
                    cg_puts(cg, "\n", 1);
                    cg_puts(cg, "    .ascii \"", 12);
                    // ⚠️ 特别点 1：cmsg_ptr == 0 时不能 ls_print_str
                    or (cmsg_ptr != 0) {
                        ls_bit64 mi = 0;
                        loop (; mi < cmsg_len ; ; ;) {
                            ls_print_str_fd(cg.out_fd, cmsg_ptr + mi, 1);
                            mi = mi + 1;
                        };
                    };
                    emit_str(cg, "\"\n", 2);

                    ci = ci + 1;
                };
                fi2 = fi2 + 1;
            };
            m = m + 1;
        };
        emit_str(cg, "    .ascii \"LSPROOFE\"\n", 22);
    };

    return 0;
}

// ============================================================
// 单独构建入口（改名 codegen_cli，避免与 main.ls 的 main 撞符号）
// 用法：codegen [--emit-asm] <源文件>  → 汇编打到 stdout
// 单独测试时由 build/ 临时入口调 codegen_cli。
// ============================================================
open ls_bit64 codegen_cli:(ls_bit64)argc,argv:(ls_bit64)argv{
    ls_arena_init(67108864);   // 64MB
    ls_bit64 a1 = ls_argv_at(argv, 1);
    ls_bit64 fpath = a1;
    ls_bit64 ea = as_lit("--emit-asm");
    or (str_eq(a1, 10, ea, 10) == 1) {
        fpath = ls_argv_at(argv, 2);
    };
    ls_bit64_size fpath_len = ls_strlen(fpath);

    Loader *l = loader_new();
    collect_modules(l, fpath, fpath_len);

    IrBuilder *big_ib = ir_builder_new(256);

    ls_bit64 li = 0;
    loop (; li < l.n_mods ; ; ;) {
        ls_bit64 *mp[] = l.mod_paths;
        ls_bit64 *ml[] = l.mod_path_lens;
        ls_bit64 mpath = mp[li];
        ls_bit64_size mpath_len = ml[li];

        ls_bit64_symbol fd = ls_open(mpath, 0, 0);
        or (fd < 0) {
            ls_emit_print_str("error: cannot open file\n");
            return 1;
        };
        ls_mem *bm = ls_alloc(1048576);
        ls_bit64 buf = bm;
        ls_bit64 n = ls_read(fd, buf, 1048576);
        ls_close(fd);

        Parser *p = parser_new(buf, n, 256);
        sema_tokenize(p);
        ls_bit64 ast_id = parse_module(p);
        or (p.status != 0) { return 2; };

        SymTab *st = symtab_new();
        big_ib.p = p;
        big_ib.st = st;

        ls_bit64 mid = build_module(big_ib, ast_id);
        or (big_ib.status != 0) {
            ls_emit_print_str("error: build IR failed\n");
            return 3;
        };

        li = li + 1;
    };

    Codegen *cg = ls_codegen_create(1, 1);
    ls_codegen_all(cg, big_ib);
    return 0;
}

// 自举 codegen 入口（与其他层 xxx_run 统一命名）；Makefile 临时 entry 调此函数
open ls_bit64 codegen_run:(ls_bit64)argc,argv:(ls_bit64)argv{
    return codegen_cli:argc,argv:argv;
}
