// call_proto_fn_arg.ls
// 旧 '@' 协议已废弃（2026-11-29）。本文件保留作回归：
//   断言旧写法必须**编译失败**并给出「@ 契约语法已废弃」提示。
// 期望：编译失败
module main;
// 用例 3：传参本身是函数调用
//   @funA(getFive())：传参为函数调用 → 按「有表达式」处理
//   getFive() 返回 5，funA 返回 5 + 1 = 6
// 期望退出码：6
open ls_bit64 getFive() { return 5; }
open ls_bit64 funA(ls_bit64 a) { return a + 1; }
ls_bit64 main() {
    ls_bit64 V = @funA(getFive());
    return V;
}
