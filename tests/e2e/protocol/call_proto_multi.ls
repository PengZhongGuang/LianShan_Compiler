module main;
// 期望退出码：3
// 多传参：1 + 2 = 3
open ls_bit64 funA(ls_bit64 a, ls_bit64 b) { return a + b; }
ls_bit64 main() {
    ls_bit64 V = @funA(1, 2);
    return V;
}
