module main;
// 期望：编译失败
// 用例 2：谓词编译期可折叠且为假 → 编译期报错
open ls_bit64 fun(ls_bit64 x) { return x + 1; }
ls_bit64 main() {
    ls_bit64 r = @fun(1 == 0);
    return r;
}
