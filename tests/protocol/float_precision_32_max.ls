// 测试：ls_bit1_bit8_bit23 最大精度极限（IEEE 754 binary32 精确边界）
// 期望退出码：42
//
// 本用例按「真正的单精度」来要求（尾数 23 位 → ULP of 1.0 = 2^-23 = FLT_EPSILON）
//   ＊ 如果连山的 ls_bit1_bit8_bit23 实际按 double 运算，本用例会失败 —— 这是预期的
//     失败信号，说明类型名是单精度但运算是双精度，需要 IR/codegen 层加
//     cvtss2sd / cvtsd2ss 才修。
//
// 覆盖点：
//   ① 1.0 + 2^-23  ≠ 1.0                 （一个 ULP，必须能分辨）
//   ② 1.0 + 2^-24  == 1.0                （半个 ULP，round-to-even 舍回）
//   ③ 2^-23 + 2^-23 == 2 * 2^-23         （相邻可表示数）
//   ④ 2^-23 * 2^23  == 1.0               （量级还原）
//
// ===== C 语言基准（gcc，float 类型，已实测四条全部成立）=====
//   float one = 1.0f, q = 1.1920928955078125e-07f;   // 2^-23
//   (one + q)           != one   → true
//   (one + q/2.0f)      == one   → true
//   (q + q)             == 2.0f*q → true
//   (q * 8388608.0f)    == one   → true   // 2^23
//
// 注意：本用例若失败（得 2），说明 ② 不成立 —— 单精度没有按 23 位尾数舍入。

module main;

ls_bit64 main:(){
    ls_bit1_bit8_bit23 one = 1.0;

    /* 2^-23 = FLT_EPSILON，binary32 在 1.0 处的 ULP */
    ls_bit1_bit8_bit23 q = 0.00000011920928955078125;

    ls_bit1_bit8_bit23 s1 = one + q;          /* ① */
    ls_bit1_bit8_bit23 s2 = one + q / 2.0;    /* ② */
    ls_bit1_bit8_bit23 s3 = q + q;            /* ③ */
    ls_bit1_bit8_bit23 s4 = q * 8388608.0;    /* ④ 2^23 */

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
