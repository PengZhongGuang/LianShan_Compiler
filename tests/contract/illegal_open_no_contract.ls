module main;
// 编译参数: --strict-contract
// 期望：编译失败（仅 --strict-contract）
// 期望 stderr：open 函数有参数时必须写函数契约 @被调函数(传参)
open ls_bit64 plain(ls_bit64 x) { return x; }
ls_bit64 main() { return plain(1); }
