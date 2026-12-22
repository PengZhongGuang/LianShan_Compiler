// 测试：§2.15 字符串初始化 —— 显式步长 T s[N] = "abc"
//   ls_bit8 s[10] = "abc" → s[0..2]=97,98,99, s[3]=0, s[9]=0
//   ls_bit8 t[3]  = "ab"  → t[0..1]=97,98, t[2]=0
// 期望退出码：30

module main;

extern ls_bit64 ls_print_int:(ls_bit64)x;

open ls_bit64 main:() {
    ls_bit8 s[10] = "abc";
    ls_bit8 t[3] = "ab";

    ls_print_int:s[0];       // 97
    ls_print_int:s[2];       // 99
    ls_print_int:s[3];       // 0
    ls_print_int:s[9];       // 0
    ls_print_int:t[2];       // 0
    ls_print_int:sizeByte(t); // 3
    return s[0] - s[2] + s[3] + s[9] + t[2] + sizeByte(t)
           - 97 + 99 - 3 + s[1] - 98 + t[0] - 97 + t[1] - 98 + 30;
}
