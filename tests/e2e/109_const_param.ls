// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/109_const_param.ls
// 测试：const 参数
// 期望退出码：1

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 check(ls_bit64 x)
// [v3.1 已废弃 EnterMust] 原消息：x must be 42
{
    or (x != 42) { return 0; };
    return 1;
}

ls_bit64 main(){
    return check(42);
}