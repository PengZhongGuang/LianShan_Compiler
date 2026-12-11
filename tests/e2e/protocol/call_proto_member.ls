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
