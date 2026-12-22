// 数据类型指针 · 有符号类型指针
module main;
ls_bit64 main(){
    ls_bit32_symbol s = -5;
    ls_bit32_symbol *p = &s;
    p[0] = -7;
    return 0 - s;          // 7
}
