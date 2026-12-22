// 期望退出码：0
// ★ 2026-11-25（§9.8）：负数要正确输出前置 '-'，且小数取绝对值后的部分。
module t222_print_float_negative;

extern ls_void ls_print_float:(ls_bit1_bit11_bit52)x;
extern ls_void ls_print_int:(ls_bit64)x;

ls_bit64 main:() {
    ls_print_float:(-3.14159);  /* -3.142 */
    ls_print_int:9;
    ls_print_float:(-0.001);    /* -0.001 */
    return 0;
}
