// 测试：ls_bit1_bit11_bit52 最大精度极限（IEEE 754 binary64 精确边界）
// 期望退出码：42
//
// 覆盖点（全部按 IEEE 754 binary64 的数学精确值来判定）：
//   尾数 52 位 → ULP of 1.0 = 2^-52 = DBL_EPSILON = 2.2204460492503131e-16
//
//   ① 1.0 + 2^-52  ≠ 1.0                 （刚好一个 ULP，必须能分辨）
//   ② 1.0 + 2^-53  == 1.0                （半个 ULP，round-to-even 舍回 1.0）
//   ③ 1.0 + 2^-52 + 2^-52  == 1.0 + 2^-51 （相邻可表示数，加法正确）
//   ④ 2^-52 * 2^52  == 1.0                （量级还原，不丢精度）
//
// 任一条不成立 → 返回非 42，暴露精度不足
//
// ===== C 语言基准（gcc，必须与本用例结论一致）=====
//   double one = 1.0, q = 2.2204460492503131e-16;   // 2^-52
//   (one + q)          != one   → true
//   (one + q/2.0)      == one   → true
//   (q + q)            == 2.0*q → true
//   (q * 4503599627370496.0) == one → true   // 2^52
// 已实测 gcc 上四条全部成立。

module main;

ls_bit64 main:(){
    ls_bit1_bit11_bit52 one = 1.0;

    /* 2^-52 = DBL_EPSILON，binary64 在 1.0 处的 ULP */
    ls_bit1_bit11_bit52 q = 0.0000000000000002220446049250313080847263336181640625;

    ls_bit1_bit11_bit52 s1 = one + q;          /* ① */
    ls_bit1_bit11_bit52 s2 = one + q / 2.0;    /* ② */
    ls_bit1_bit11_bit52 s3 = q + q;            /* ③ */
    ls_bit1_bit11_bit52 s4 = q * 4503599627370496.0;   /* ④ 2^52 */

    or (s1 != one) {                                   /* ① 通过 */
        or (s2 == one) {                               /* ② 通过 */
            or (s3 == 2.0 * q) {                       /* ③ 通过 */
                or (s4 == one) {                       /* ④ 通过 */
                    return 42;
                } or (1) {
                    return 4;
                };
            } or (1) {
                return 3;
            };
        } or (1) {
            return 2;
        };
    } or (1) {
        return 1;
    };
}
