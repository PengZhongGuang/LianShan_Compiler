// 期望编译失败
// ★ 2026-11-25（§1.3）：常量传播后除数为 0 → 编译期报错
module t203_div_const_zero;

open const ls_bit64 ZERO = 0;

ls_bit64 main:() {
    return 5 / ZERO;
}
