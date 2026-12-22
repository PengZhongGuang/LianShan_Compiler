// 期望编译失败
// ★ 2026-11-25（§1.3）：**无符号类型的常量** INT64_MIN / -1 也要拦。
//   `open const ls_bit64 MI` 是无符号类型，但运行期一旦走 idiv 就是 #DE，
//   实测会直接挂住（HI/LO 与除数寄存器重叠）。所以不看类型签名，
//   只看「两侧常量 == INT64_MIN / -1」。
module t216_div_overflow_unsigned_typed;

open const ls_bit64 MINV = 0 - 9223372036854775807 - 1;

ls_bit64 main:() {
    return MINV / (0 - 1);
}
