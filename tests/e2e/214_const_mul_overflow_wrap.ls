// 期望退出码：0
// ★ 2026-11-25（§1.4）：常量乘法溢出同样按 64 位回绕。
//   1e12 * 1e12 = 1e24，超出 64 位 → 回绕成 2003764205206896640。
//   原缺陷：折叠器 `a * b` 有符号溢出是 UB，实测折出错误值。
module t214_const_mul_overflow_wrap;

extern ls_void ls_print_int:(ls_bit64)x;

ls_bit64 main:() {
    ls_print_int:(1000000000000 * 1000000000000);
    return 0;
}
