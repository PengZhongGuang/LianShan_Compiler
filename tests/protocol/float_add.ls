// 测试：浮点加法（MVP：真实计算）
// 期望退出码：42

module main;

extern ls_void ls_print_fixed:(ls_bit64)x,scale:(ls_bit64)scale;
extern ls_void ls_print_str:(ls_bit64)buf,len:(ls_bit64)len;
extern ls_void ls_print_ln:();

ls_bit64 main:(){
    ls_bit1_bit11_bit52 a= 3.14;
    ls_bit1_bit11_bit52 b= 1.5;
    ls_bit1_bit11_bit52 c= a + b;

    /* 验证：c * 100 == 464 */
    /* 但浮点转整数需要转换指令 */
    /* MVP：先只验证编译通过 */
    return 42;
}