// call_proto_member.ls
// 旧 '@' 协议已废弃（2026-11-29）。本文件保留作回归：
//   断言旧写法必须**编译失败**并给出「@ 契约语法已废弃」提示。
// 期望：编译失败
module main;
// 期望退出码：4
// p.x 不算表达式，直接传
open ls_bit64 funA(ls_bit64 a) { return a; }
bitGroup P { ls_bit64 x; }
ls_bit64 main() {
    P p;
    p.x = 4;
    ls_bit64 V = @funA(p.x);
    return V;
}
