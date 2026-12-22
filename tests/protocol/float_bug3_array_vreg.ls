// BUG-3 回归：浮点数组元素读取后丢失 float 标记（被当整数做 I2F）
//
// ★ 状态：PASS（2026-11-17 已修，本用例作回归守护，勿删）
//   修复前实得见文末「修复前」一栏；现在应得 42。
//
// ===== 现象 =====
//   ls_bit1_bit11_bit52 a[4];
//   a[0] = 1.5;
//   ls_bit1_bit11_bit52 s = 0.0 + a[0];   // s 算出来是天文数字，不是 1.5
//
// ===== 汇编证据（ls_clang -S）=====
//       mov -200(%rbp), %rax
//       mov (%rax), %rax            ; 取 double 的 8 字节位模式 —— 正确
//       mov %rax, -208(%rbp)
//       mov -208(%rbp), %rax
//       cvtsi2sd %rax, %xmm0        ; ❌ 把这个位模式当整数转成 double
//
//   1.5 位模式 = 0x3FF8000000000000 = 4609434218613702656（十进制），
//   当整数转 double 后是 4.6e18 量级 → 任何浮点比较都错。
//
// ===== 根因 =====
//   src/ir/ir_builder.c  build_subscript()  （约 371-540 行）
//   情况 A（struct 字段数组）/ 情况 B（连续块数组）/ 情况 C（指针数组）
//   三个分支里所有 `return dst;` 都**没有**设置
//       ib->current_func->vreg_is_float[dst] = LS_TRUE;
//   → build_binary 里 `is_float = vreg_is_float[lhs] || vreg_is_float[rhs]`
//     判断失败 → 走整数路径 → 触发 I2F 提升或整数加法
//
//   对照：普通浮点变量（无数组）完全正常，见 /tmp/eq2.ls。
//
// 期望退出码：42
// 当前实际：12（第 ② 项失败）

module main;

ls_bit64 main:(){
    ls_bit1_bit11_bit52 a[4];
    a[0] = 1.5;
    a[1] = 2.5;
    a[2] = 3.5;
    a[3] = 4.5;

    ls_bit1_bit11_bit52 x0 = a[0];      /* ① 直接取值 */
    ls_bit1_bit11_bit52 s  = 0.0 + a[1];/* ② 参与加法 */
    ls_bit1_bit11_bit52 sum = 0.0;      /* ③ 累加 */
    sum = sum + a[0];
    sum = sum + a[1];
    sum = sum + a[2];
    sum = sum + a[3];
    ls_bit1_bit11_bit52 m = a[2] * 2.0; /* ④ 参与乘法 */

    or (x0 == 1.5) {
        or (s == 2.5) {
            or (sum == 12.0) {
                or (m == 7.0) {
                    return 42;
                } or (1) { return 14; };
            } or (1) { return 13; };
        } or (1) { return 12; };
    } or (1) { return 11; };
}
