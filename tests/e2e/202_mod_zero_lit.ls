// 期望编译失败
// ★ 2026-11-25（§1.3）：常量模零 → 编译期报错
module t202_mod_zero_lit;

ls_bit64 main:() {
    return 5 % 0;
}
