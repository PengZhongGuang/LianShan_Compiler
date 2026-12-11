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
