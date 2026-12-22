// tests/e2e/273_rule18_return_missing_decl.ls
// 本用例：ENSURE: 谓词编译期折叠为假 → 必须报错
// 期望编译失败
module main;

ENSURE:(1 > 2) ls_bit64 f:(ls_bit64)a {
    return a;
}

ls_bit64 main:() {
    return f:1;
}
