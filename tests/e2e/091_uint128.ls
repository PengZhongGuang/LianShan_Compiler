// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/091_uint128.ls
// 测试：LS_UInt128
// 期望退出码：42

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

import ls_uint128;

extern ls_bit64 ls_arena_init:(ls_bit64)size;

ls_bit64 main(){
    ls_arena_init:1048576;

    LS_UInt128 *a = make_u128(305419896, 2596069104);
    LS_UInt128 *b = make_u128(305419896, 2596069104);
    LS_UInt128 *c = make_u128(305419896, 0);

    or (u128_eq(a, b) == 1) {
        or (u128_eq(a, c) == 0) {
            return 42;
        } or (1) {
            return 1;
        };
    } or (1) {
        return 2;
    };
}