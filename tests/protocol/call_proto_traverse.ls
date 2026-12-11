// call_proto_traverse.ls
// 旧 '@' 协议已废弃（2026-11-29）。本文件保留作回归：
//   断言旧写法必须**编译失败**并给出「@ 契约语法已废弃」提示。
// 期望：编译失败
module main;
// 穿透：main → @funA(x) → funA 内 return @funB(a)
// 无 --protocol-print 时应静默返回 6
// 期望退出码：6
open ls_bit64 funB(ls_bit64 a) { return a + 1; }
open ls_bit64 funA(ls_bit64 a) { return @funB(a); }
ls_bit64 main() {
    ls_bit64 x = 5;
    ls_bit64 V = @funA(x);
    return V;
}
