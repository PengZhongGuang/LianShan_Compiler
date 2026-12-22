// 测试：定点数输出
// 期望退出码：0

module main;

extern ls_void ls_print_fixed:(ls_bit64)x,(ls_bit64)scale;
extern ls_void ls_print_str:(ls_bit8*)buf,(ls_bit64)len;

ls_bit64 main:(){
    ls_print_fixed:123456,3;
    ls_print_str:"\n",1;
    ls_print_fixed:42,0;
    ls_print_str:"\n",1;
    ls_print_fixed:(-500),2;
    ls_print_str:"\n",1;
    return 0;
}
