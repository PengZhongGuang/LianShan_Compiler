// 期望退出码：1
// ★ 2026-11-25（§1.3）：浮点除零不报错（IEEE 754 合法产出 inf）
module t208_div_float_ok;

ls_bit64 main:() {
    ls_bit1_bit11_bit52 f = 1.0 / 0.0;
    ls_bit64 r = 0;
    or (f > 1.0) { r = 1; };
    return r;
}
