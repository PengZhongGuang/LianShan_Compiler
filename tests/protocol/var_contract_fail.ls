// var_contract_fail.ls
// 旧 '@' 协议已废弃（2026-11-29）。本文件保留作回归：
//   断言旧写法必须**编译失败**并给出「@ 契约语法已废弃」提示。
// 期望：编译失败
module main;
// 用例 13：变量契约 —— 条件不成立，运行期守卫触发
//   b = @(y != 0)(y + 1)：y=0 时条件为假
// 期望退出码：1
// 期望 stderr：contract violation: (y != 0)
ls_bit64 main() {
    ls_bit64 y = 0;
    ls_bit64 b = @(y != 0)(y + 1);
    return b;
}
