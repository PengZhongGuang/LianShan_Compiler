module main;
// 用例 15：变量契约 —— 谓词没引用被声明变量（无初始值形态）
ls_bit64 main() {
    ls_bit64 z = 5;
    ls_bit64 b = @(z != 0);
    return b;
}
// 期望：编译失败
