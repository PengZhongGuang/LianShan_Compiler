// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/040_const_used.ls
// 测试：const 作为表达式
// 期望退出码：15

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 main(){
    const ls_bit64 a = 5;
    const ls_bit64 b = 10;
    return a + b;
}
