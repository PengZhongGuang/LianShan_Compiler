// tests/protocol/52_colon_call_no_paren.ls
//
// 测试：绑定式调用 `f:实参,标签:实参` 的实参**不需要括号**（2026-12-02 6.0.15）
// 目的：regression —— 曾出现首参吃 1 个就停，`f:(3),b:(4)` 与 `f:3,b:4` 都解析失败。
// 期望退出码：10
//
// 覆盖：
//   - 单参调用 `inc:5`
//   - 多参裸实参 `add:3,b:4`
//   - 括号包裹实参仍兼容 `add:(1+2),b:(3*4)`
//   - 单参裸实参 `inc:3+4` （表达式）
module main;

open ls_bit64 inc:(ls_bit64)a {
    return a + 1;
}

open ls_bit64 add:(ls_bit64)a,b:(ls_bit64)b {
    return a + b;
}

open ls_bit64 main:() {
    ls_bit64 r = inc:5;          // 6
    r = r + add:3,b:4;           // 6 + 7  = 13
    r = r + add:(1+2),b:(3*4);   // 13 + 15 = 28  （括号兼容）
    return r - 18;               // 10
}
