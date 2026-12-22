// 期望退出码：0
// ★ 2026-11-25（§9.8 / §11.3）：ls_print_float 原「恒输出 0.011」，已修。
//   根因一：函数从 %rdi 取参数，但 codegen 的浮点形参一律走 %xmm0
//           → 拿到残留整数指针，位模式恒定。
//   根因二：小数位循环在 syscall 之后才存余数，而 syscall 会覆盖 %rdx
//           → 后两位小数恒为 0（142 打成 100）。
//   现在与 C 的 %.3f 对齐。
module t220_print_float_basic;

extern ls_void ls_print_float:(ls_bit1_bit11_bit52)x;
extern ls_void ls_print_int:(ls_bit64)x;

ls_bit64 main:() {
    ls_print_float:1.5;       /* 1.500 */
    ls_print_int:9;
    ls_print_float:3.25;      /* 3.250 */
    ls_print_int:9;
    ls_print_float:0.0;       /* 0.000 */
    return 0;
}
