module main;
// 用例 11：谓词内禁止出现 @
//   ★ 守门员要求 @ 前必须是空格/换行，所以嵌套 @ 必须用空格分隔
ls_bit64 f(ls_bit64 y) { return @( @(y != 0)); }
ls_bit64 main() { return f(1); }
// 期望：编译失败
