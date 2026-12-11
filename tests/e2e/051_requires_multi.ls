// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/051_requires_multi.ls
// 测试：多个 @EnterMust
// 期望退出码：5

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 divide(ls_bit64 a,ls_bit64 b)
// [v3.1 已废弃 EnterMust] 原消息：divisor cannot be zero
// [v3.1 已废弃 EnterMust] 原消息：divisor cannot be zero
// [v3.1 已废弃 EnterMust] 原消息：dividend must be positive
{
    or (b == 0) { return 0; };
    or (a <= 0) { return 0; };
    return a / b;
}

ls_bit64 main(){
    return divide(10, 2);
}
