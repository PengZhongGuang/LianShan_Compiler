// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/128_stop_or_outside_err.ls
// 测试：orNext 在 or 链外
// 期望编译失败
//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 main(){
    orNext;       // ← 编译报错
    return 0;
}