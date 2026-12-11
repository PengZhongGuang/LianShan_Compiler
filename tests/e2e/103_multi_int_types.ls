// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/103_multi_int_types.ls
// 测试：多整数类型（语法接受）
// 期望退出码：42

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 main(){
    ls_bit8 a= 42;
    ls_bit16 b= 42;
    ls_bit32 c= 42;
    ls_bit64 d= 42;
    return a + b + c + d - 126;
}