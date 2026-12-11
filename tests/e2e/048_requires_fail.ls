// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/048_requires_fail.ls
// 测试：显式 @requires 常量实参违反（编译期折叠，编译失败）
// 期望编译失败

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

fn divide(ls_bit64 a, ls_bit64 b) -> ls_bit64
@requires(b != 0, "divisor cannot be zero")
{
    return a / b;
}

ls_bit64 main(){
    return divide(10, 0);
}
