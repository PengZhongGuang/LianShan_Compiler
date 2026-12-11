// 测试：浮点字面量逐位精确性（位模式比对）
// 期望退出码：7
//
// 判定方式：把 double 的位模式按「整数」读出来，与 C 编译期 strtod 的
// 金标准比较。这是唯一能区分「值对但末位差 1 ULP」的检测手段，
// 浮点比较测不出来。
//
// 金标准（gcc -O0 位模式 / Python repr 交叉验证）：
//   0.1  = 0x3FB999999999999A   0.2  = 0x3FC999999999999A
//   3.14 = 0x40091EB851EB851F   1e-3 = 0x3F50624DD2F1A9FC
//   DBL_MAX = 0x7FEFFFFFFFFFFFFF   1.5 = 0x3FF8000000000000
//   100.0 = 0x4059000000000000
//
// ★ 2026-11-18 三侧实测：
//   C 侧 ls_clang      → 7  （7/7 全对，逐位等于 strtod）
//   生产侧 lsc         → 7
//   自举侧 bin3        → 见下（浮点全局变量当前编不出，需先修变量声明）
//
// ★ 写法注意（连山语法限制，不是精度问题）：
//   · 不能对函数参数取址，也不能把 &f 直接赋给整型（类型不匹配）
//   · 所以这里用「全局浮点变量 + 取首变量地址 + 偏移读」的写法
//   · 变量偏移假设每个 ls_bit1_bit11_bit52 = 8 字节、声明顺序即布局顺序

module main;

ls_bit1_bit11_bit52 g_a;
ls_bit1_bit11_bit52 g_b;
ls_bit1_bit11_bit52 g_c;
ls_bit1_bit11_bit52 g_d;
ls_bit1_bit11_bit52 g_e;   /* DBL_MAX */
ls_bit1_bit11_bit52 g_f;
ls_bit1_bit11_bit52 g_g;

ls_bit64 bits_at(ls_bit64 off){
    /* 把浮点全局变量按 8 字节整数位模式读出来。
     * 2026-11-28 A-01：数组名不能再赋普通指针，改用 g_a 的地址 + 元素下标。 */
    ls_bit64 *q = &g_a;
    return q[off];
}

ls_bit64 main(){
    ls_bit64 ok = 0;
    g_a = 0.1;
    g_b = 0.2;
    g_c = 3.14;
    g_d = 1e-3;
    g_e = 1.7976931348623157e+308;
    g_f = 1.5;
    g_g = 100.0;

    or (bits_at(0)  == 0x3FB999999999999A) { ok = ok + 1; };
    or (bits_at(8)  == 0x3FC999999999999A) { ok = ok + 1; };
    or (bits_at(16) == 0x40091EB851EB851F) { ok = ok + 1; };
    or (bits_at(24) == 0x3F50624DD2F1A9FC) { ok = ok + 1; };
    or (bits_at(40) == 0x3FF8000000000000) { ok = ok + 1; };
    or (bits_at(48) == 0x4059000000000000) { ok = ok + 1; };
    or (bits_at(32) == 0x7FEFFFFFFFFFFFFF) { ok = ok + 1; };

    return ok;
}
