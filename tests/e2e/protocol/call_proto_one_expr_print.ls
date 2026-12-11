module main;
// 用例 2b：多传参恰好一个带表达式 + 打印
//   每个传参都应打印，序号 0/1/2
// 期望退出码：14
// 期望编译参数：--protocol-print
// 期望 stderr：[proto] funA#1 = 7
open ls_bit64 funA(ls_bit64 a, ls_bit64 b, ls_bit64 c) { return a + b + c; }
ls_bit64 main() {
    ls_bit64 a = 5;
    ls_bit64 b = 7;
    ls_bit64 c = 2;
    ls_bit64 V = @funA(a, b != 0, c);
    return V;
}
