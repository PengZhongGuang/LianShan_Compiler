module main;
// 用例 10：返回契约不能用于 ls_void 函数
ls_void f() { return @(1 == 1); }
ls_bit64 main() { f(); return 0; }
// 期望：编译失败
