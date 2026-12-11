module main;
// 期望：编译失败
// 期望 stderr：返回契约的谓词形态不合法
ls_bit64 k(ls_bit64 y) { return @(y > 0 && y < 10); }
ls_bit64 main() { return k(5); }
