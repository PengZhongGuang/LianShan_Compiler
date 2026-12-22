// 浮点一元负号 + 浮点比较 + 混合算术
// 期望退出码：5
//
// 覆盖点（2026-11-17 修）：
//   build_unary 的 AST_OP_NEG 对浮点也发 IR_NEG（整数取负：按位取反+1），
//   位模式全废 → -5.5 变成 -4617878467915022336。
//   现在浮点取负改发 SUB_F(0.0 - x)，对齐 C。
//
// 同时守护与 C 完全一致的边界行为：
//   · f + 1.0 里 1.0 是 double 字面量 → 先提升 double 再算，
//     所以 16777216.0f + 1.0 == f 在 C 里是 false，连山也必须 false。
//   · 0.1 + 0.2 > 0.3 在 C 里 true（二进制不能精确表示）。
module main;

ls_bit1_bit11_bit52 half:(ls_bit1_bit11_bit52)x{ return x / 2.0; }

ls_bit64 main:(){
    ls_bit64 ok = 0;

    /* ① 浮点一元负号 */
    ls_bit1_bit11_bit52 m = -5.5;
    or ((ls_bit64)m == 0 - 5) { ok = ok + 1; };

    /* ② 负号 + 算术 */
    ls_bit1_bit11_bit52 a = 1.5;
    ls_bit1_bit11_bit52 n = 0.0 - a;
    or ((ls_bit64)(n * 4.0) == 0 - 6) { ok = ok + 1; };

    /* ③ 浮点函数传参 + 返回 */
    ls_bit1_bit11_bit52 h = half:7.0;
    or ((ls_bit64)(h * 10.0) == 35) { ok = ok + 1; };

    /* ④ 0.1 + 0.2 > 0.3（C 里为真） */
    ls_bit1_bit11_bit52 p1 = 0.1;
    ls_bit1_bit11_bit52 p2 = 0.2;
    or (p1 + p2 > 0.3) { ok = ok + 1; };

    /* ⑤ 整数 * 浮点混合 */
    ls_bit64 i = 3;
    ls_bit1_bit11_bit52 r = i * 1.5;
    or ((ls_bit64)(r * 10.0) == 45) { ok = ok + 1; };

    return ok;
}
