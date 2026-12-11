module main;
// 期望：编译失败
// 期望 stderr：变量契约违反：初始值在编译期求值不满足条件
ls_bit64 main() {
    ls_bit64 b = @(1 == 0)(5);
    return b;
}
