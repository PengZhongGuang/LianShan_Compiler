module main;
// 期望退出码：6
// 三传参：a + b + c = 6
open ls_bit64 funA(ls_bit64 a, ls_bit64 b, ls_bit64 c) { return a + b + c; }
ls_bit64 main() {
    ls_bit64 V = @funA(1, 2, 3);
    return V;
}
