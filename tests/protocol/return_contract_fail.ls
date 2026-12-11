// return_contract_fail.ls
// 旧 '@' 协议已废弃（2026-11-29）。本文件保留作回归：
//   断言旧写法必须**编译失败**并给出「@ 契约语法已废弃」提示。
// 期望：编译失败
module main;
// 用例 8：返回契约 —— 条件不成立，运行期守卫触发
//   return @(y != 0)：y=0 时条件为假 → 打印报错后 return 0
// 期望退出码：0
// 期望 stderr：contract violation: (y != 0)
ls_bit64 f(ls_bit64 y) {
    return @(y != 0);
}
ls_bit64 main() {
    return f(0);
}
