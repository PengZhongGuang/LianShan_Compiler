// 测试：浮点比较全部六种运算符（< <= > >= == !=）
// 期望退出码：42
//
// 覆盖点：每种比较都给出 true/false 两种情形，共 12 个判定
//   只用 3.14 与 1.5 两个数（3.14 > 1.5）
//
// ===== C 语言基准（gcc，已实测）=====
//   double a=3.14, b=1.5, c=3.14;
//   a >  b  → 1     a >  c  → 0
//   a >= b  → 1     a >= c  → 1
//   a <  b  → 0     a <  c  → 0
//   a <= b  → 0     a <= c  → 1
//   a == b  → 0     a == c  → 1
//   a != b  → 1     a != c  → 0
//   12 项全对 → 42

module main;

ls_bit64 main:(){
    ls_bit1_bit11_bit52 a = 3.14;
    ls_bit1_bit11_bit52 b = 1.5;
    ls_bit1_bit11_bit52 c = 3.14;

    ls_bit64 ok = 0;

    or (a > b)  { ok = ok + 1; };
    or (a > c)  { return 1; };      /* 不该成立 */
    or (a >= b) { ok = ok + 1; };
    or (a >= c) { ok = ok + 1; };
    or (a < b)  { return 2; };      /* 不该成立 */
    or (a < c)  { return 3; };      /* 不该成立 */
    or (a <= b) { return 4; };      /* 不该成立 */
    or (a <= c) { ok = ok + 1; };
    or (a == b) { return 5; };      /* 不该成立 */
    or (a == c) { ok = ok + 1; };
    or (a != b) { ok = ok + 1; };
    or (a != c) { return 6; };      /* 不该成立 */

    /* 只有 6 个「该成立」的判定累加到 ok */
    or (ok == 6) {
        return 42;
    };
    return 7;
}
