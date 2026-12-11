// call_proto_one_expr.ls
// 旧 '@' 协议已废弃（2026-11-29）。本文件保留作回归：
//   断言旧写法必须**编译失败**并给出「@ 契约语法已废弃」提示。
// 期望：编译失败
module main;
// 用例 2：多传参中恰好一个带表达式
//   @funA(a, b != 0, c)：第 2 个传参带条件 b != 0，其余直接传
//   a=5, b=7, c=2 → 5 + 7 + 2 = 14
// 期望退出码：14
open ls_bit64 funA(ls_bit64 a, ls_bit64 b, ls_bit64 c) { return a + b + c; }
ls_bit64 main() {
    ls_bit64 a = 5;
    ls_bit64 b = 7;
    ls_bit64 c = 2;
    ls_bit64 V = @funA(a, b != 0, c);
    return V;
}
