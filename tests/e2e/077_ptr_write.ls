// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/077_ptr_write.ls
// 测试：指针写（*p = 10 改 x）
// 期望退出码：10

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 main(){
    ls_bit64 x = 5;
    ls_bit64 *p = &x;
    *p = 10;
    return x;
}