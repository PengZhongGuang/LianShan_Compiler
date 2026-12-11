// call_proto_fn_arg_mix.ls
// 旧 '@' 协议已废弃（2026-11-29）。本文件保留作回归：
//   断言旧写法必须**编译失败**并给出「@ 契约语法已废弃」提示。
// 期望：编译失败
module main;
// 用例 3b：函数调用 + 普通变量混用
//   @funA(getVal(), y)：getVal() 是调用（有表达式），y 直接传
//   3 + 4 = 7
// 期望退出码：7
// 期望编译参数：--protocol-print
// 期望 stderr：[proto] funA#0 = 3
open ls_bit64 getVal() { return 3; }
open ls_bit64 funA(ls_bit64 a, ls_bit64 b) { return a + b; }
ls_bit64 main() {
    ls_bit64 y = 4;
    ls_bit64 V = @funA(getVal(), y);
    return V;
}
