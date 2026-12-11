module main;
// 期望：编译失败
// 用例 4：谓词形态不合法（&& 复合）→ 编译期报错
open ls_bit64 fun(ls_bit64 x) { return x + 1; }
ls_bit64 main() {
    ls_bit64 b = 5;
    ls_bit64 r = @fun(b >= 3 && b <= 10);
    return r;
}
