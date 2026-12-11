module main;
// 函数重复定义：同名函数定义了两次 → 必须报错（不能等汇编器 symbol '_g' is already defined）
// 期望编译失败：函数重复定义
ls_bit64 g(ls_bit64 x) {
    return x + 1;
}
ls_bit64 g(ls_bit64 x) {
    return x + 2;
}
ls_bit64 main() { return g(1); }
