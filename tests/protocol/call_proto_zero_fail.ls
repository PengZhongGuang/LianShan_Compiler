module main;
// 期望：编译失败
// 零传参 → 编译报错
open ls_bit64 funA(ls_bit64 a) { return a; }
ls_bit64 main() {
    ls_bit64 V = @funA();
    return V;
}
