// call_proto_mixed.ls
// 旧 '@' 协议已废弃（2026-11-29）。本文件保留作回归：
//   断言旧写法必须**编译失败**并给出「@ 契约语法已废弃」提示。
// 期望：编译失败
module main;
// 期望退出码：8
// 混合：x != 0 走契约，y 直接传 → 5 + 3 = 8
open ls_bit64 funA(ls_bit64 a, ls_bit64 b) { return a + b; }
ls_bit64 main() {
    ls_bit64 x = 5;
    ls_bit64 y = 3;
    ls_bit64 V = @funA(x != 0, y);
    return V;
}
