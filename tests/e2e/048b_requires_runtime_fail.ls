// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/048b_requires_runtime_fail.ls
// 测试：显式 @EnterMust 运行时失败（变量实参，返回 0）
// 期望退出码：0

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 divide(ls_bit64 a,ls_bit64 b)
// [v3.1 已废弃 EnterMust] 原消息：divisor cannot be zero
{
    or (b == 0) { return 0; };
    return a / b;
}

ls_bit64 main(){
    ls_bit64 b = 0;
    return divide(10, b);   /* b 是变量，运行时检查失败 → 返回 0 */
}