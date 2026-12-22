// 325_bare_lit_paren_arg_err — 字面量加 () 实参 → 同样禁止
//
// 背景（2026-12-17）：同 324（C 版 parser.c 的 bare 检查对 INT_LIT 也生效）。
// 期望编译失败

module main;

extern ls_bit64 fx:(ls_bit64)a;

ls_bit64 main:(){
    return fx:(7);
}
