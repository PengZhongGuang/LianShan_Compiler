// 期望编译失败
// ★ 2026-11-25（§1.3）：常量折叠后除数为 0 → 编译期报错
module t204_div_folded_zero;

ls_bit64 main:() {
    return 5 / (5 - 5);
}
