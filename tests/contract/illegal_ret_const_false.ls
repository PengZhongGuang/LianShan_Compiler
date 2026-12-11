module main;
// 期望：编译失败
// 期望 stderr：返回契约违反：条件在编译期求值为假
ls_bit64 h() { return @(2 < 1); }
ls_bit64 main() { return h(); }
