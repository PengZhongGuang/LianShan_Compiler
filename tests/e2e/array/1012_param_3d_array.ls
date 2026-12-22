// 测试：§9.13/9.21 三维形参数组 T a[2][3][4] + 窄类型形参数组
// 期望退出码：59

module main;

extern ls_bit64 ls_print_int:(ls_bit64)x;

open ls_bit64 f3:(ls_bit64)a[2][3][4] { return a[1][2][3]; }
open ls_bit64 f8:(ls_bit8)a[5] { return a[2]; }
open ls_bit64 f16:(ls_bit16)a[5] { return a[3]; }

open ls_bit64 main:() {
    ls_bit64 t[2][3][4]; t[1][2][3] = 99;
    ls_bit8 b[5]; b[2] = 20;
    ls_bit16 c[5]; c[3] = 60;
    // ★ 2026-12-07 新铁律：实参里禁止嵌套调用 → 先存变量再传
    ls_bit64 v3 = f3:t;
    ls_bit64 v8 = f8:b;
    ls_bit64 v16 = f16:c;
    ls_print_int:v3;   // 99
    ls_print_int:v8;   // 20
    ls_print_int:v16;  // 60
    return (f3:t) - (f8:b) - (f16:c) + 40;   // 99-20-60+40 = 59
}
