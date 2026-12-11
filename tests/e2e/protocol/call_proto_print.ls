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
