// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/099_ls_spec.ls
// 测试：LS_Spec 头文件
// 期望退出码：42

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

import ls_spec;

extern ls_bit64 ls_arena_init:(ls_bit64)size;

ls_bit64 main(){
    ls_arena_init:1048576;

    /* 创建证明义务 */
    LS_ProofObligation *o = ls_spec_obligation_new(0, 0, 12345);

    /* 未证明 */
    or (ls_spec_status(o) != LS_PROOF_PENDING) {
        return 1;
    } or (1) {
        /* 标记已证 */
        ls_spec_mark_proved(o);
        or (ls_spec_status(o) != LS_PROOF_PROVED) {
            return 2;
        } or (1) {
            /* 不变式检查 */
            or (ls_invariant_check(1) == 1) {
                or (ls_invariant_check(0) == 0) {
                    return 42;
                } or (1) {
                    return 4;
                };
            } or (1) {
                return 3;
            };
        };
    };
}