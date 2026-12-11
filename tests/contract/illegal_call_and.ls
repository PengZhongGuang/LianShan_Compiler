module main;
// 期望：编译失败
// 期望 stderr：函数协议的传参表达式形态不合法
open ls_bit64 funA(ls_bit64 x) { return x; }
ls_bit64 main() {
    ls_bit64 x = 1;
    ls_bit64 y = 2;
    @funA(x > 5 && y < 10);
    return 0;
}
