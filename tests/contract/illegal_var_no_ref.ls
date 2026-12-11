module main;
// 期望：编译失败
// 期望 stderr：变量契约的谓词必须引用初始值里出现的变量
ls_bit64 main() {
    ls_bit64 z = 5;
    ls_bit64 b = @(q >= 0)(z + 1);
    return b;
}
