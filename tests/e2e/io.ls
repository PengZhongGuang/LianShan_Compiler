// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/io.ls
// 模块 io（供 import 测试使用，不是独立测试）
//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module io;

open ls_bit64 add:(ls_bit64)x,y:(ls_bit64)y{
    return x + y;
}

open ls_bit64 mul:(ls_bit64)x,y:(ls_bit64)y{
    return x * y;
}

open ls_bit32 helper(){
    return 999;
}
