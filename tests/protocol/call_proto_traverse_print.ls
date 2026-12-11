// call_proto_traverse_print.ls
// 旧 '@' 协议已废弃（2026-11-29）。本文件保留作回归：
//   断言旧写法必须**编译失败**并给出「@ 契约语法已废弃」提示。
// 期望：编译失败
module main;
// 用例 1：函数传参不带表达式 → 穿透 + 打印
// 三层穿透：main → @funA(x) → funA 内 return @funB(a) → funB 内 return @funC(b)
//   a = 5 → funC(a+1) = 6 → funB 原样返回 → funA 原样返回
// --protocol-print 时应打三行，序号都是 0（各自函数内第一个传参）
//   三层打印的入参都是 5（funC 的返回值 6 不参与打印）
// 期望退出码：6
// 期望编译参数：--protocol-print
// 期望 stderr：[proto] funC#0 = 5
open ls_bit64 funC(ls_bit64 a) { return a + 1; }
open ls_bit64 funB(ls_bit64 a) { return @funC(a); }
open ls_bit64 funA(ls_bit64 a) { return @funB(a); }
ls_bit64 main() {
    ls_bit64 x = 5;
    ls_bit64 V = @funA(x);
    return V;
}
