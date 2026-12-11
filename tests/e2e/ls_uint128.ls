// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/ls_uint128.ls
// 连山底层库 —— 128 位无符号整数（用 struct 模拟）
//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module ls_uint128;

extern ls_mem *ls_alloc (ls_bit64 n);

open bitGroup LS_UInt128 {
    ls_bit64 lo;
    ls_bit64 hi;
}

 open LS_UInt128 *make_u128(ls_bit64 hi,ls_bit64 lo){
    LS_UInt128 *r = ls_alloc(16);
    r.lo = lo;
    r.hi = hi;
    return r;
}

open ls_bit64 u128_eq( LS_UInt128 *a, LS_UInt128 *b)
// [v3.1 已废弃 EnterMust] 原消息：a cannot be NULL
// [v3.1 已废弃 EnterMust] 原消息：a cannot be NULL
// [v3.1 已废弃 EnterMust] 原消息：b cannot be NULL
{
    or (a == 0) { return 0; };
    or (b == 0) { return 0; };
    or (a.lo != b.lo) {
        return 0;
    } or (1) {
        or (a.hi != b.hi) {
            return 0;
        } or (1) {
            return 1;
        };
    };
}