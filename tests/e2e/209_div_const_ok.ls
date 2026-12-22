// 期望退出码：25
// ★ 2026-11-25（§1.3）：常量除法正常，不能被误伤
module t209_div_const_ok;

open const ls_bit64 A = 100;
open const ls_bit64 B = 4;

ls_bit64 main:() {
    return A / B;
}
