// 数据类型指针 · 各宽度指针（bit8/16/32/64）
module main;
ls_bit64 main(){
    ls_bit8  a = 7; ls_bit8  *p1 = &a; p1[0] = 8;
    ls_bit16 b = 7; ls_bit16 *p2 = &b; p2[0] = 9;
    ls_bit32 c = 7; ls_bit32 *p3 = &c; p3[0] = 10;
    ls_bit64 d = 7; ls_bit64 *p4 = &d; p4[0] = 11;
    return a + b + c + d;  // 38
}
