module main;
// 用例 3c：传参是布尔返回函数调用（形态 B）
//   @funA(is_ok(x))：is_ok 返回 ls_bool 且恰一个实参 → 传参取 x
//   x = 5 → funA 得 5 + 1 = 6
// 期望退出码：6
open ls_bool is_ok(ls_bit64 v) { return v > 0; }
open ls_bit64 funA(ls_bit64 a) { return a + 1; }
ls_bit64 main() {
    ls_bit64 x = 5;
    ls_bit64 V = @funA(is_ok(x));
    return V;
}
