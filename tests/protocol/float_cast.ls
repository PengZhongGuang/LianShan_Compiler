// 浮点显式强转：浮点 ↔ 整数 / 浮点 ↔ 浮点
// 期望退出码：6
//
// 覆盖点（2026-11-17 修）：
//   build_cast 原来只有 ls_ir_emit_mov（按位搬运），
//   (ls_bit64)1.666 拿到的是 double 位模式 4610184818251357764，不是 1。
//   现在四条路径都走正确指令：
//     浮点 → 整数   F2I      (cvttsd2si，截断，对齐 C 的 (int)3.9 == 3)
//     整数 → 浮点   I2F      (cvtsi2sd)
//     f32  → f64    F32_TO_F64 (cvtss2sd)
//     f64  → f32    F64_TO_F32 (cvtsd2ss)
module main;
ls_bit64 main:(){
    ls_bit64 ok = 0;

    // 1. 浮点 → 整数（截断，不是四舍五入）
    ls_bit1_bit11_bit52 a = 1.6666666;
    ls_bit64 ia = (ls_bit64)a;
    or (ia == 1) { ok = ok + 1; };
    ls_bit1_bit11_bit52 neg = -5.5;
    ls_bit64 in = (ls_bit64)neg;
    or (in == 0 - 5) { ok = ok + 1; };

    // 2. 整数 → 浮点
    ls_bit64 k = 7;
    ls_bit1_bit11_bit52 dk = (ls_bit1_bit11_bit52)k;
    or (dk * 2.0 == 14.0) { ok = ok + 1; };

    // 3. f64 → f32（精度收窄）
    ls_bit1_bit11_bit52 big = 16777216.0;
    ls_bit1_bit8_bit23 fb = (ls_bit1_bit8_bit23)big;
    ls_bit1_bit8_bit23 one = 1.0;
    or (fb + one == fb) { ok = ok + 1; };

    // 4. f32 → f64（提升）
    ls_bit1_bit8_bit23 t = 3.0;
    ls_bit1_bit11_bit52 td = (ls_bit1_bit11_bit52)t;
    or (td == 3.0) { ok = ok + 1; };

    // 5. 整数强转老行为不被破坏
    ls_bit64 wide = 300;
    ls_bit8 narrow = (ls_bit8)wide;
    or (narrow == 44) { ok = ok + 1; };

    // 6. 浮点算术与 C 一致（除法 / 负数 / 累积误差）
    ls_bit1_bit11_bit52 s = 0.0;
    ls_bit64 i = 0;
    loop (i = 0; i < 10; i = i + 1; ; ) { s = s + 0.1; };
    or ((ls_bit64)(s * 1000.0) == 999) { ok = ok + 1; };

    // ok 记录通过的项数（共 6 项）
    return ok;
}
