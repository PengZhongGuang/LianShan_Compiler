module main;
// 期望：编译失败
// 用例 6：谓词为一元运算 → 编译期报错
open ls_bit64 fun(ls_bit64 x) { return x; }
ls_bit64 main() {
    ls_bit64 b = 1;
    ls_bit64 r = @fun(!b);
    return r;
}
