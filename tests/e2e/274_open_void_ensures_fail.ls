// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/274_open_void_ensures_fail.ls
// v3.1：open + ls_void 写返回契约 → 必须报错（ls_void 函数不能用返回契约）
// 期望编译失败
//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

open ls_void f:(ls_bit64)a{
    or (a == 0) { return; };
    return @(a > 0);
}

ls_bit64 main() {
    return 0;
}
