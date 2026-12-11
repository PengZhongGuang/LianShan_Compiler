// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/041_const_error.ls
// 测试：const 不可赋值（应该编译失败）
// 期望编译失败

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 main(){
    const ls_bit64 x = 5;
    x = 10;
    return x;
}
