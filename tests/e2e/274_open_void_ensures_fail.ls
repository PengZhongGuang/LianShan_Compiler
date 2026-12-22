// tests/e2e/274_open_void_ensures_fail.ls
// 本用例：ls_void 函数不能写返回契约（父项无返回值）
// 期望编译失败
module main;

ENSURE:(a > 0) ls_void f:(ls_bit64)a {
    return;
}

ls_bit64 main:() {
    return 0;
}
