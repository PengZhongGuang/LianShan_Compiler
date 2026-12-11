// call_proto_multi.ls
// 旧 '@' 协议已废弃（2026-11-29）。本文件保留作回归：
//   断言旧写法必须**编译失败**并给出「@ 契约语法已废弃」提示。
// 期望：编译失败
module main;
// 期望退出码：3
// 多传参：1 + 2 = 3
open ls_bit64 funA(ls_bit64 a, ls_bit64 b) { return a + b; }
ls_bit64 main() {
    ls_bit64 V = @funA(1, 2);
    return V;
}
