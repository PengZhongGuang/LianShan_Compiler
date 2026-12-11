// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/125_guard_const_err.ls
// 测试：契约常量折叠（规则 5，调用点常量违反 @guard）
// 期望编译失败

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 divide(ls_bit64 a, ls_bit64 b)
@guard(b != 0, "divisor cannot be zero")
{
    return a / b;
}

ls_bit64 main(){
    return divide(10, 0);   /* 编译期应报错：b 是常量 0 */
}