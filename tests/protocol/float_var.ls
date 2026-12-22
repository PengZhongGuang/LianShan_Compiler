// 测试：浮点变量
// 期望退出码：7

module main;

ls_bit64 main:(){
    ls_bit1_bit11_bit52 x= 3.14;
    ls_bit1_bit11_bit52 y= x;    /* 赋值（MVP：都是 0） */
    return 7;
}