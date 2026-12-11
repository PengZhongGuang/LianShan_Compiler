// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/273_rule18_return_missing_decl.ls
// v3.1：@OutputEnsures 已删除，规则 18 作废。
// 本用例改测：返回契约谓词编译期折叠为假 → 必须报错
// 期望编译失败
//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

open ls_bit64 f:(ls_bit64)a{
    or (a == 0) { return 0; };
    return @(1 > 2);
}

ls_bit64 main() {
    return f:1;
}
