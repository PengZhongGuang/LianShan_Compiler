// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/053_ensures_fail.ls
// 测试：返回契约条件在编译期可折叠且为假 → 编译报错
// 期望编译失败

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 wrong()
{
    return @(5 == 100);
}

ls_bit64 main(){
    return wrong();
}
