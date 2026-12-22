// 测试：输出 16 进制
// 期望退出码：0

module main;

extern ls_void ls_print_hex:(ls_bit64)x;
extern ls_void ls_print_str:(ls_bit8*)buf,(ls_bit64)len;

ls_bit64 main:(){
    ls_print_hex:0;
    ls_print_str:"\n",1;
    ls_print_hex:255;
    ls_print_str:"\n",1;
    ls_print_hex:3735928559;
    ls_print_str:"\n",1;
    return 0;
}
