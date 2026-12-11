// call_proto_print.ls
// 旧 '@' 协议已废弃（2026-11-29）。本文件保留作回归：
//   断言旧写法必须**编译失败**并给出「@ 契约语法已废弃」提示。
// 期望：编译失败
module main;
// --protocol-print 时应输出 [proto] funA#0 = 5
// 期望退出码：6
// 期望编译参数：--protocol-print
// 期望 stderr：[proto] funA#0 = 5
open ls_bit64 funA(ls_bit64 a) { return a + 1; }
ls_bit64 main() {
    ls_bit64 V = @funA(5);
    return V;
}
