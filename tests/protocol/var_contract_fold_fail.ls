module main;
// 用例 14：变量契约 —— 编译期可折叠且为假，直接编译报错
ls_bit64 main() {
    ls_bit64 b = @(1 == 0)(5);
    return b;
}
// 期望：编译失败
