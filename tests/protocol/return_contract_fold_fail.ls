module main;
// 用例 9：返回契约 —— 编译期可折叠且为假，直接编译报错
ls_bit64 f() { return @(2 < 1); }
ls_bit64 main() { return f(); }
// 期望：编译失败
