// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/014_call_chain.ls
// 测试：函数调用链
// 期望退出码：11

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 inc:(ls_bit64)x{
    return x + 1;
}

ls_bit64 add_ten:(ls_bit64)x{
    return x + 10;
}

ls_bit64 main(){
    return inc:(add_ten:0);
}
