module main;
// 用例 16：@OutputEnsures 已废弃，必须报编译错误
ls_bit64 f(ls_bit64 y) @OutputEnsures(y != 0) {
    return y;
}
ls_bit64 main() { return f(1); }
// 期望：编译失败
