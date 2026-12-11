module main;
// 期望：编译失败
// 期望 stderr：ls_void 函数内不能出现 return
ls_void g() { return @(1 == 1); }
ls_bit64 main() { g(); return 0; }
