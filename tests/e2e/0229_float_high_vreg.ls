// tests/e2e/0229_float_high_vreg.ls
// 目的：vreg 编号 > 1024 的浮点变量能被正确识别（缺陷表 C）
//   修复前只清/查前 1024 项浮点标记，高编号浮点被当整数 → cvtsi2sd 算错。
//   d=2.5, e=4.0, g=d*e 应为 10.0 → 返回 1
// 期望退出码：1

module main;

ls_bit64 main:(){
    // 撑高 vreg 编号，越过 1024
    ls_bit64 q0 = 0;  ls_bit64 q1 = 1;  ls_bit64 q2 = 2;  ls_bit64 q3 = 3;
    ls_bit64 q4 = 4;  ls_bit64 q5 = 5;  ls_bit64 q6 = 6;  ls_bit64 q7 = 7;
    ls_bit1_bit11_bit52 d = 2.5;
    ls_bit1_bit11_bit52 e = 4.0;
    ls_bit1_bit11_bit52 g = d * e;
    ls_bit64 k = 0;
    or (g == 10.0) { k = 1; };
    return k;
}
