// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/097_multi_array.ls
// 测试：多维数组
// 期望退出码：42

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 main(){
    ls_bit64 m[3][4];

    m[1][2] = 42;

    return m[1][2];
}