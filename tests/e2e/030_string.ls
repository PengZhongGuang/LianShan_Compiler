// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/030_string.ls
// 测试：字符串字面量
// 期望退出码：5

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 main(){
    ls_bit64 s = "hello";
    return 5;
}
