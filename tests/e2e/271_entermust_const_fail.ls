// tests/e2e/271_entermust_const_fail.ls
// 本用例：ENSURE: 谓词在编译期可折叠且为假 → 必须报错
// 期望编译失败
module main;

ENSURE:(5 == 100) ls_bit64 f:(ls_bit64)a {
    return a;
}

ls_bit64 main:() {
    return f:0;
}
