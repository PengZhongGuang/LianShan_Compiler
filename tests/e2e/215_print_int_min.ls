// 期望退出码：0
// ★ 2026-11-25（§1.5）：`ls_print_int` 打印 INT64_MIN 必须正确。
//   原缺陷：负数走 `neg rax`，对 INT64_MIN 回绕仍是自己 → 当无符号
//   巨大数 `div` 展开，输出 20 位错数字，且缓冲区溢出。
//   现在用 C 的标准写法 `-(x+1)` + 前导位进位。
module t215_print_int_min;

extern ls_void ls_print_int:(ls_bit64)x;

ls_bit64 main:() {
    ls_print_int:(0 - 9223372036854775807 - 1);   /* 期望 -9223372036854775808 */
    return 0;
}
