// tests/protocol/56_colon_bare_arith_fail.ls
//
// 测试：绑定式调用裸实参带运算 → 必须加 ()（2026-12-07 规范）
// 期望：编译失败（parse error「运算的变量需要加 `()`」）
module main;

ls_bit32 funcC:(ls_bit32)a{ return a * 2; }

ls_bit64 main(){
    ls_bit32 a = 11;
    ls_bit32 d = funcC:a + 1;   // 非法：有运算必须 funcC:(a + 1)
    return d;
}
