module main;
// 用例 2c：多传参中带表达式的那个编译期求值为假 → 编译失败
//   b 是 const 0 → b != 0 恒假 → sema 报错
// 期望：编译失败
open ls_bit64 funA(ls_bit64 a, ls_bit64 b, ls_bit64 c) { return a + b + c; }
ls_bit64 main() {
    open const ls_bit64 b = 0;
    ls_bit64 a = 5;
    ls_bit64 c = 2;
    ls_bit64 V = @funA(a, b != 0, c);
    return V;
}
