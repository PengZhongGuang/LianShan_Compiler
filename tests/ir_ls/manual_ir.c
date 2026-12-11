/* tests/ir_ls/manual_ir.c
 *
 * S5.1.4: 手工构造 43 条 inst（覆盖 IrOp 全部 op）
 * 和 tests/e2e/s51_4_manual.ls 的 manual_ir_test 逐条对齐
 */

#include "../../src/ir/ir.h"
#include <stdio.h>

int main(void) {
    IrModule* m = ls_ir_module_create("test");
    IrFunc* fn = ls_ir_func_create("main", 0);
    ls_ir_module_add_func(m, fn);

    int v0 = ls_ir_new_vreg(fn);
    int v1 = ls_ir_new_vreg(fn);
    int v2 = ls_ir_new_vreg(fn);
    int l0 = ls_ir_new_label(fn);
    int l1 = ls_ir_new_label(fn);

    // 43 个 op 全覆盖（和 manual_ir_test 逐条对齐）
    ls_ir_emit_simple(fn, IR_NOP);
    ls_ir_emit_mov_imm(fn, v0, 42);
    ls_ir_emit_mov(fn, v1, v0);
    ls_ir_emit_load(fn, v2, v0);
    ls_ir_emit_store(fn, v0, v1);
    ls_ir_emit_addr(fn, v2, v0);
    ls_ir_emit_binary(fn, IR_ADD, v2, v0, v1);
    ls_ir_emit_add_imm(fn, v2, v0, 8);
    ls_ir_emit_binary(fn, IR_SUB, v2, v0, v1);
    ls_ir_emit_binary(fn, IR_MUL, v2, v0, v1);
    ls_ir_emit_binary(fn, IR_DIV, v2, v0, v1);
    ls_ir_emit_binary(fn, IR_MOD, v2, v0, v1);
    ls_ir_emit_unary(fn, IR_NEG, v2, v0);
    ls_ir_emit_float_mov(fn, v2, v0);
    ls_ir_emit_float_const(fn, v2, "3.14");
    ls_ir_emit_float_binary(fn, IR_ADD_F, v2, v0, v1);
    ls_ir_emit_float_binary(fn, IR_SUB_F, v2, v0, v1);
    ls_ir_emit_float_binary(fn, IR_MUL_F, v2, v0, v1);
    ls_ir_emit_float_binary(fn, IR_DIV_F, v2, v0, v1);
    ls_ir_emit_float_to_int(fn, v2, v0);
    ls_ir_emit_float_binary(fn, IR_CMP_EQ_F, v2, v0, v1);
    ls_ir_emit_float_binary(fn, IR_CMP_NE_F, v2, v0, v1);
    ls_ir_emit_float_binary(fn, IR_CMP_LT_F, v2, v0, v1);
    ls_ir_emit_float_binary(fn, IR_CMP_GT_F, v2, v0, v1);
    ls_ir_emit_float_binary(fn, IR_CMP_LE_F, v2, v0, v1);
    ls_ir_emit_float_binary(fn, IR_CMP_GE_F, v2, v0, v1);
    ls_ir_emit_binary(fn, IR_AND, v2, v0, v1);
    ls_ir_emit_binary(fn, IR_OR, v2, v0, v1);
    ls_ir_emit_binary(fn, IR_XOR, v2, v0, v1);
    ls_ir_emit_unary(fn, IR_NOT, v2, v0);
    ls_ir_emit_binary(fn, IR_SHL, v2, v0, v1);
    ls_ir_emit_binary(fn, IR_SHR, v2, v0, v1);
    ls_ir_emit_binary(fn, IR_CMP_EQ, v2, v0, v1);
    ls_ir_emit_binary(fn, IR_CMP_NE, v2, v0, v1);
    ls_ir_emit_binary(fn, IR_CMP_LT, v2, v0, v1);
    ls_ir_emit_binary(fn, IR_CMP_GT, v2, v0, v1);
    ls_ir_emit_binary(fn, IR_CMP_LE, v2, v0, v1);
    ls_ir_emit_binary(fn, IR_CMP_GE, v2, v0, v1);
    ls_ir_emit_label(fn, l0);
    ls_ir_emit_jump(fn, l1);
    ls_ir_emit_jump_if(fn, v0, l0);
    ls_ir_emit_jump_if_not(fn, v0, l1);
    ls_ir_emit_param(fn, 0, v0);
    ls_ir_emit_call(fn, v2, "foo");
    ls_ir_emit_ret(fn, v0);
    ls_ir_emit_ret(fn, -1);
    ls_ir_emit_str(fn, v2, "hello");
    ls_ir_emit_label(fn, l1);

    ls_ir_module_dump(m, stdout);
    return 0;
}