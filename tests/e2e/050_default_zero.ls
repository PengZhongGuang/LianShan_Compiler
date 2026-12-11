// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/050_default_zero.ls
// 测试：默认契约（数字 0 编译通过）
// 期望退出码：0

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 divide:(ls_bit64)a,b:(ls_bit64)b{
    return a / b;
}

ls_bit64 main(){
    return divide:0,b:1;
}
