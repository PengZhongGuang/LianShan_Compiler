// 测试：输出整数
// 期望退出码：0

module main;

extern ls_void ls_print_int:(ls_bit64)x;
extern ls_void ls_print_str:(ls_bit8*)buf,(ls_bit64)len;

ls_bit64 main:(){
    ls_print_int:42;
    ls_print_str:"\n",1;
    ls_print_int:(-123);
    ls_print_str:"\n",1;
    ls_print_int:0;
    ls_print_str:"\n",1;
    return 0;
}
