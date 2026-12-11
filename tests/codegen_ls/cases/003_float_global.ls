// 浮点全局变量赋值（C 版 IR 有 ADDR_GLOBAL，自举版缺失 → op=47 UNKNOWN）
module main;
ls_bit1_bit11_bit52 g_a;
ls_bit64 main(){
    g_a = 0.1;
    return 0;
}
