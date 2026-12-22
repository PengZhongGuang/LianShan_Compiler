// tests/bugs/bug3_f32_loop_accumulate.ls
//
// ★ 2026-12-06 回归用例：float 局部在 loop 跨迭代累加（曾迭代≥2次归零）
// 根因：float 变量赋 f64 值缺窄化 + f32 实参传函数缺 f64 提升。
// f64→f32 窄化不对时，循环第 2 次读 acc 的低 32 位 = double 低位 = 0。
// 退出码 0 = 通过。

module main;

ls_bit64 main(){
    ls_bit1_bit8_bit23 acc = 1.0;
    ls_bit64 k = 0;
    loop(; k < 3 ; k = k + 1 ; ;) {
        acc = acc * 10.0;
    };
    ls_bit64 s = acc;
    or (s == 1000) { return 0; };
    return s;
}
