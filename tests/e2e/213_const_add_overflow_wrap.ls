// 期望退出码：0
// ★ 2026-11-25（§1.4）：常量加法溢出必须按 64 位回绕，且与 C 一致。
//   `INT64_MAX + 1` 在 C 里（uint64_t）回绕成 0x8000000000000000 = -2^63。
//   原缺陷：折叠器用 C 的有符号 `a + b`，是 UB，实测折出错误值。
//   现在溢出不再折叠 → 交给运行期 imul/add 回绕，与 C 逐位一致。
module t213_const_add_overflow_wrap;

extern ls_void ls_print_int:(ls_bit64)x;

ls_bit64 main:() {
    ls_print_int:(9223372036854775807 + 1);   /* 期望打印 -9223372036854775808 */
    return 0;
}
