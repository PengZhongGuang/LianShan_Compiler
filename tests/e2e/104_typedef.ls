// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/104_typedef.ls
// 测试：typedef
// 期望退出码：42

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

bitNickName ls_bit64 my_int;

ls_bit64 main(){
    my_int x= 42;
    return x;
}