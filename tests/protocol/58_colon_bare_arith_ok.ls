// tests/protocol/58_colon_bare_arith_ok.ls
//
// 测试：绑定式调用运算加 () 合法 + 裸单原子合法（2026-12-07 规范）
// 期望退出码：0
module main;

open ls_bit32 funcC:(ls_bit32)a { return a * 2; }

open ls_bit64 main:() {
    ls_bit32 a = 11;
    ls_bit32 Z = 11;
    ls_bit32 r1 = funcC:a;            // 裸变量 22
    ls_bit32 r2 = funcC:(a + 1);      // 运算加 () 24
    ls_bit32 r3 = funcC:(a * Z - 5);  // 232
    return r1 - 22 + r2 - 24 + r3 - 232;
}
