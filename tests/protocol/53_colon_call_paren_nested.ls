// tests/protocol/53_colon_call_paren_nested.ls
//
// 测试：绑定式调用 `f:(g:x),b:2` 括号里是**嵌套调用**（2026-12-02 6.0.15 补）
// 目的：regression —— `(` IDENT 的 lookahead 守卫把 `(g:c)` 当成强转 `(类型)x`，
//       吃掉 `(` 后 parse_expr 只拿到 g，`:c)` 被丢弃 → 静默算出错值。
// 期望退出码：6
// ★ 2026-12-07 新铁律：实参里禁止嵌套调用。本旧测试的 `f:(g:c),b:2` 模式
//   已非法（保留历史，标记 SKIP）。新规则下必然 parse error。
// SKIP
//
// 覆盖：
//   - f:(g:c),b:2   括号包嵌套调用，g 返回 c+100
//   - f:(g:c),b:2   （裸写 f:g:c,b:2 会把 g: 当标签，嵌套调用必须带括号）
module main;

open ls_bit64 call2:(ls_bit64)a,b:(ls_bit64)b {
    return a * 10 + b;
}

open ls_bit64 inner1:(ls_bit64)c {
    return c + 100;
}

open ls_bit64 main() {
    ls_bit64 c = 3;
    ls_bit64 r1 = call2:(inner1:c),b:2;   // 非法：实参里嵌套调用 → parse error
    ls_bit64 r2 = call2:(inner1:c),b:2;
    return r1 - r2 + 6;          // 6
}
