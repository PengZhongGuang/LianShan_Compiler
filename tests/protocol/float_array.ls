// 测试：浮点数组元素的读取与算术
// 期望退出码：42
//
// ★ 状态：PASS（2026-11-17 已修，本用例作回归守护，勿删）
//
//   修复前的根因（留档，勿删）：
//     【BUG】浮点数组元素参与算术时，被误当成整数做 I2F（cvtsi2sd）
//       证据（-S 看汇编）：
//           mov (%rax), %rax          ; 取 double 的 8 字节位模式 —— 正确
//           cvtsi2sd %rax, %xmm0      ; ❌ 把位模式当整数转 double
//       1.5 的位模式 = 0x3FF8000000000000，当整数转 double 后是天文数字。
//       根因：build_subscript 的 4 个 return dst 都没设 vreg_is_float[dst]。
//
//   修法（见 src/ir/ir_builder.c）：
//     · VarBinding 加 type_name
//     · scope_push_multi_array 加 elem_type 形参（数组走这个函数，不是 scope_push）
//     · 4 处 return 统一改走 finish_subscript_load(ib, dst, 元素类型)
//
module main;

ls_bit64 main:(){
    ls_bit1_bit11_bit52 a[4];
    a[0] = 1.5;
    a[1] = 2.5;
    a[2] = 3.5;
    a[3] = 4.5;

    /* ① 单元素直接比较 */
    ls_bit1_bit11_bit52 x0 = a[0];

    /* ② 元素参与加法 */
    ls_bit1_bit11_bit52 s = 0.0 + a[1];

    /* ③ 多元素累加 */
    ls_bit1_bit11_bit52 sum = 0.0;
    sum = sum + a[0];
    sum = sum + a[1];
    sum = sum + a[2];
    sum = sum + a[3];

    /* ④ 元素参与乘法 */
    ls_bit1_bit11_bit52 m = a[2] * 2.0;

    or (x0 == 1.5) {                       /* ① */
        or (s == 2.5) {                    /* ② */
            or (sum == 12.0) {             /* ③ */
                or (m == 7.0) {            /* ④ */
                    return 42;
                } or (1) {
                    return 14;
                };
            } or (1) {
                return 13;
            };
        } or (1) {
            return 12;
        };
    } or (1) {
        return 11;
    };
}
