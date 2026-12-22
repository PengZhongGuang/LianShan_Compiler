// 测试：浮点语法（MVP 按 ls_bit64 处理）
// 期望退出码：42

module main;

ls_bit64 main:(){
    ls_bit1_bit8_bit23 f= 0;
    ls_bit1_bit11_bit52 d= 0;
    ls_bit64 x = 42;
    return x;
}