// 测试：浮点 ABI（参数 / 返回值）
// 期望退出码：42

module main;

ls_bit1_bit11_bit52 add_f:(ls_bit1_bit11_bit52)a,b:(ls_bit1_bit11_bit52)b{
    return a + b;
}

ls_bit1_bit11_bit52 mix:(ls_bit64)a,b:(ls_bit1_bit11_bit52)b {
    ls_bit1_bit11_bit52 c= 2.0;
    return b * c;
}

ls_bit64 main:(){
    ls_bit1_bit11_bit52 x= add_f:3.14,b:1.5;    /* 4.64 */
    ls_bit64 y = x * 10;                     /* F2I: 46 */

    ls_bit1_bit11_bit52 z= mix:1,b:2.5;          /* 5.0 */
    ls_bit64 w= z * 10;                     /* F2I: 50 */

    return y - 4;                              /* 42 */
}