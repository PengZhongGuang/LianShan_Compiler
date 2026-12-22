// 测试：float（MVP 简化，按 64 位存）
// 期望退出码：42

module main;

ls_bit64 main:(){
    ls_bit1_bit8_bit23 x= 1.5;
    ls_bit1_bit8_bit23 y= 2.5;
    ls_bit1_bit8_bit23 z= x + y;    /* 4.0 */
    ls_bit64 w= z * 10;          /* F2I: 40 */
    return w + 2;                   /* 42 */
}