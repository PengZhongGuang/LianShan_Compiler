// tests/protocol/54_colon_call_paren_arg.ls
//
// 测试：绑定式调用实参用括号包裹 `f:(x),b:2` / `f:(1+2),b:(3*4)`（2026-12-02 6.0.15 补）
// 目的：regression —— 原实参循环遇到 `(` 且下一 token 是 IDENT 时，误判成强转
//       直接走 parse_expr，吃不到 `)`，后续 `,b:...` 错位 → 静默算出错值。
// 期望退出码：0
//
// 覆盖：
//   - f:x,b:2          裸变量（括号只给含运算的表达式）
//   - f:(1+2),b:(3*4)  算术表达式被括号包，首参省略标签（f 的形参名是 a）
module main;

open ls_bit64 f:(ls_bit64)a,b:(ls_bit64)b {
    return a * 10 + b;
}

open ls_bit64 main:() {
    ls_bit64 x = 3;
    /* ★ 2026-12-07：给没有运算的变量加 () 已禁止 → 去掉 x 的括号 */
    ls_bit64 r1 = f:x,b:2;          // 32
    ls_bit64 r2 = f:(1+2),b:(3*4);  // 42
    return r1 - 32 + r2 - 42;       // 0
}
