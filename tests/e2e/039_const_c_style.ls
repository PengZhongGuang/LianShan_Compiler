// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/039_const_c_style.ls
// 测试：const C 风格
// 期望退出码：10

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 main(){
    const ls_bit64 x = 10;
    return x;
}
