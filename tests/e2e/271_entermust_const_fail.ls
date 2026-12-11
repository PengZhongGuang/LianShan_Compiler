// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/271_entermust_const_fail.ls
// v3.1：@EnterMust/@OutputEnsures 已删除，改用函数体显式检查
// 本用例：返回契约谓词在编译期可折叠且为假 → 必须报错
// 期望编译失败
//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

open ls_bit64 f:(ls_bit64)a{
    or (a <= 0) { return 0; };
    return @(5 == 100);
}

ls_bit64 main() {
    return f:0;
}
