// 期望编译失败
// ★ 2026-11-25（§1.3）：有符号常量溢除 INT64_MIN / -1 → 编译期报错
//   被除数是编译期常量（open const 算出 INT64_MIN），显式强转成有符号类型；
//   除数是常量 -1 → 两侧都可判定 → 必须拦在编译期。
module t211_signed_div_overflow_const;

open const ls_bit64 MINV = 0 - 9223372036854775807 - 1;

ls_bit64 main:() {
    return (ls_bit64_symbol)MINV / (0 - 1);
}
