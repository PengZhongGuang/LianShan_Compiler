// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/105_typedef_ptr.ls
// 测试：typedef 指针别名
// 期望退出码：10

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

bitNickName ls_bit64 *int_ptr;

ls_bit64 main(){
    ls_bit64 x = 10;
    int_ptr p= &x;
    return *p;
}