// 测试：浮点计算 + 转整数
// 期望退出码：42

module main;

ls_bit64 main:(){
    ls_bit1_bit11_bit52 a= 3.14;
    ls_bit1_bit11_bit52 b= 1.5;
    ls_bit1_bit11_bit52 c= a + b;    /* 4.64 */
    ls_bit1_bit11_bit52 d= c * 10;   /* 46.4 */
    ls_bit64 e= d;              /* F2I: 46 */
    return e - 4;                  /* 42 */
}