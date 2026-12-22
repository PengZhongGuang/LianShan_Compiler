// 测试：输出字符串
// 期望退出码：0

module main;

extern ls_void ls_print_str:(ls_bit8*)buf,(ls_bit64)len;

ls_bit64 main:(){
    ls_print_str:"hello\n",6;
    return 0;
}
