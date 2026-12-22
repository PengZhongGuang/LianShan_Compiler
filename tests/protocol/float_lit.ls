// 测试：浮点字面量（语法接受）
// 期望退出码：42

module main;

ls_bit64 main:(){
    ls_bit1_bit11_bit52 x= 3.14;
    ls_bit1_bit8_bit23 y= 1.5;
    ls_bit1_bit11_bit52 z= 1.5e10;
    return 42;
}