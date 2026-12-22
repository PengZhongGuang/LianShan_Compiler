// 期望退出码：0
// ★ 2026-11-25（§9.8）：小数必须四舍五入到千分位，不能直接截断。
//   0.25 的双精度是 0.24999999999999997，×1000 截断得 249（打印 .249）。
//   加 0.5 再截断 → 250。/ 0.9999 → 满 1000 要进位到整数。
module t221_print_float_rounding;

extern ls_void ls_print_float:(ls_bit1_bit11_bit52)x;
extern ls_void ls_print_int:(ls_bit64)x;

ls_bit64 main:() {
    ls_print_float:3.14159;   /* 3.142 */
    ls_print_int:9;
    ls_print_float:0.9999;    /* 1.000（进位） */
    ls_print_int:9;
    ls_print_float:0.1;       /* 0.100 */
    return 0;
}
