// 期望退出码：25
// ★ 2026-11-25（§1.3）：形参当除数 → 放行
module t207_div_param_ok;

ls_bit64 div_by:(ls_bit64)d {
    return 100 / d;
}

ls_bit64 main:() {
    return div_by:4;
}
