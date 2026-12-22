// 324_bare_var_paren_arg_err — 裸变量加 () 实参 → 解析错「禁止给没有运算的变量加 `()`」
//
// 背景（2026-12-17）：C 版 parser.c:740-760 有 bare 检查（arg_is_bare && 同行闭合）；
//   自举版 parse_call_colon 只有「括号包裹 → 剥 () parse_expr 剥 ()」，
//   没有 bare 检查 → 放过。
// 期望编译失败
//
// 规则：绑定式调用的实参加括号必须含运算。fx:(a) 的 a 是裸变量 → 禁止。

module main;

extern ls_bit64 fx:(ls_bit64)a;

ls_bit64 main:(){
    ls_bit64 a = 5;
    return fx:(a);
}
