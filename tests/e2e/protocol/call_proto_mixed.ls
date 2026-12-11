module main;
// 期望退出码：8
// 混合：x != 0 走契约，y 直接传 → 5 + 3 = 8
open ls_bit64 funA(ls_bit64 a, ls_bit64 b) { return a + b; }
ls_bit64 main() {
    ls_bit64 x = 5;
    ls_bit64 y = 3;
    ls_bit64 V = @funA(x != 0, y);
    return V;
}
