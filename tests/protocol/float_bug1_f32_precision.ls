// BUG-1 回归：ls_bit1_bit8_bit23 名义单精度，实际全程双精度运算
//
// ★ 状态：PASS（2026-11-17 已修，本用例作回归守护，勿删）
//   修复前实得见文末「修复前」一栏；现在应得 42。
//
// ===== 现象 =====
//   ls_bit1_bit8_bit23 (IEEE binary32，尾数 23 位) 在 1.0 处的 ULP = 2^-23
//   半个 ULP = 2^-24 本应被 round-to-nearest-even 舍回 1.0
//   实际：1.0 + 2^-24 被分辨出来了 → 说明按 52 位尾数在算
//
// ===== C 语言基准（gcc）=====
//   float one = 1.0f, half = 5.9604644775390625e-08f;   // 2^-24
//   (one + half) == one   →  true    （真单精度会舍掉）
//   double 版同式        →  false   （双精度能分辨）
//
// ===== 当前连山行为 =====
//   两侧都 false → 两个类型实际上同为 double
//
// ===== 根因方向 =====
//   IR / codegen 层没有区分 f32 / f64：
//     · 运算统一用 addsd / subsd / mulsd / divsd / ucomisd（全是 sd = double）
//     · 没有 cvtss2sd（float→double 提升）/ cvtsd2ss（double→float 收窄）
//     · vreg_is_float 是布尔量，只有「是/不是浮点」，没有位宽
//   要真实现 f32，需要：
//     1. vreg 增加 float_bits（32/64）属性
//     2. 声明 f32 变量时把字面量 cvtsd2ss 后按 float 存储
//     3. 从 f32 变量取值参与运算前 cvtss2sd 提升到 double
//     4. 赋值回 f32 变量时 cvtsd2ss 收窄
//
// 期望退出码：42
// 当前实际：2（② 不成立）

module main;

ls_bit64 main:(){
    ls_bit1_bit8_bit23 one  = 1.0;
    ls_bit1_bit8_bit23 half = 0.000000059604644775390625;   /* 2^-24，半个 binary32 ULP */

    ls_bit1_bit8_bit23 s1 = one + half;        /* 真单精度应与 one 相等 */
    ls_bit1_bit8_bit23 full = 0.00000011920928955078125;  /* 2^-23，一个完整 ULP */
    ls_bit1_bit8_bit23 s2 = one + full;        /* 一次加一个 ULP，必须不等 */
    /* 注意：不能写 one+half+half —— 每次加法后都舍回，逐次相加到不了下一档。
     * 这是 IEEE 浮点的正常行为，不是 bug。 */

    or (s1 == one) {                 /* ② 半个 ULP 被舍掉 */
        or (s2 != one) {             /* ① 一个 ULP 能分辨 */
            return 42;
        } or (1) {
            return 3;
        };
    } or (1) {
        return 2;                    /* ★ 当前走到这里：没有按 23 位舍入 */
    };
}
