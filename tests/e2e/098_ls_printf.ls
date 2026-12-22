// 测试：ls_printf（编译期格式化）
// 期望退出码：0

module main;

ls_bit64 main:(){
    ls_bit64 x = 42;
    ls_bit64 y = 255;

    ls_printf:("x = %d),(y = %x\n"),x,y;

    return 0;
}