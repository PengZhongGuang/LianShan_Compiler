// tests/protocol/57_colon_bare_paren_fail.ls
//
// 测试：绑定式调用「没有运算的变量加 ()」→ 报错（2026-12-07 规范）
// 期望：编译失败（parse error「禁止给没有运算的变量加 `()`」）
module main;

ls_bit32 funcC:(ls_bit32)a{ return a * 2; }

ls_bit64 main(){
    ls_bit32 a = 11;
    ls_bit32 e = funcC:(a);     // 非法：没有运算不要加 ()
    return e;
}
