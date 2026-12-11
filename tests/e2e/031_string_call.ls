// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/031_string_call.ls
// 测试：字符串作为参数
// 期望退出码：7

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 get_len:(ls_bit8*)s{
    return 7;
}

ls_bit64 main(){
    return get_len:"hello";
}
