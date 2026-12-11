// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/036_array_single.ls
// 测试：单元素数组
// 期望退出码：42

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 main(){
    ls_bit64 a[1];
    a[0] = 42;
    return a[0];
}
