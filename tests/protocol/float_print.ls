// 测试：浮点打印
// 期望退出码：0

module main;

extern ls_bit1_bit11_bit52 ls_print_float:(ls_bit1_bit11_bit52)x;
extern ls_void ls_print_ln:();

ls_bit64 main:(){
    ls_bit1_bit11_bit52 a= 3.14;
    ls_bit1_bit11_bit52 b= 1.5;
    ls_bit1_bit11_bit52 c= a + b;

    ls_print_float:c;
    ls_print_ln:;

    return 0;
}