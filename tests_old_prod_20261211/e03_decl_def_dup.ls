module main;
// 前向声明 + 定义 + 再定义 → 仍然算重复定义（只允许一个真实定义）
// 期望编译失败：函数重复定义
ls_bit64 g(ls_bit64 x);
ls_bit64 g(ls_bit64 x) {
    return x + 1;
}
ls_bit64 g(ls_bit64 x) {
    return x + 2;
}
ls_bit64 main() { return g(1); }
