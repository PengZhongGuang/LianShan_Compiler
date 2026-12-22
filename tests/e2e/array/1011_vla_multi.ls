// 测试：§9.18 C99 VLA（一维 + 多维）
// 期望退出码：16

module main;

extern ls_bit64 ls_print_int:(ls_bit64)x;
extern ls_bit64 ls_arena_init:(ls_bit64)size;

open ls_bit64 main:() {
    ls_arena_init:1048576;
    ls_bit64 k = 5;
    ls_bit64 a[k];
    a[0] = 1; a[4] = 5;
    ls_print_int:(a[0] + a[4]);        // 6

    ls_bit64 n = 3;
    ls_bit64 m[n][n];
    m[0][0] = 1; m[2][2] = 9;
    ls_print_int:(m[0][0] + m[2][2]);  // 10
    return (a[0] + a[4]) + (m[0][0] + m[2][2]);
}
