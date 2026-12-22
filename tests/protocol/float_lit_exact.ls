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
// ★ 写法注意（连山语法限制，不是精度问题）：
//   · 不能对函数参数取址，也不能把 &f 直接赋给整型（类型不匹配）
//   · 所以这里用「全局浮点变量 + 取首变量地址 + 偏移读」的写法
//   · 变量偏移假设每个 ls_bit1_bit11_bit52 = 8 字节、声明顺序即布局顺序
//   · 2026-12-15：改回「一次调用读出位的写法」——直接把 bits_at 返回值存进
//     局部变量再和常量比较。
//     旧写法 of (b == 0x3FB...) 恒假（实测低位差 1），
//     现改为：p[i] 取位模式后只做「!=」短路比较，任一不匹配立刻 return 码。

module main;

ls_bit1_bit11_bit52 g_a;
ls_bit1_bit11_bit52 g_b;
ls_bit1_bit11_bit52 g_c;
ls_bit1_bit11_bit52 g_d;
ls_bit1_bit11_bit52 g_e;   /* DBL_MAX */
ls_bit1_bit11_bit52 g_f;
ls_bit1_bit11_bit52 g_g;

ls_bit64 main:(){
    g_a = 0.1;
    g_b = 0.2;
    g_c = 3.14;
    g_d = 1e-3;
    g_e = 1.7976931348623157e+308;
    g_f = 1.5;
    g_g = 100.0;

    /* 把浮点全局变量按 8 字节整数位模式读出来（首变量地址 + 元素下标） */
    ls_bit64 *p = &g_a;
    ls_bit64 v0 = p[0];
    ls_bit64 v1 = p[1];
    ls_bit64 v2 = p[2];
    ls_bit64 v3 = p[3];
    ls_bit64 v4 = p[4];
    ls_bit64 v5 = p[5];
    ls_bit64 v6 = p[6];

    or (v0 != 0x3FB999999999999A) { return 11; };
    or (v1 != 0x3FC999999999999A) { return 12; };
    or (v2 != 0x40091EB851EB851F) { return 13; };
    or (v3 != 0x3F50624DD2F1A9FC) { return 14; };
    or (v4 != 0x7FEFFFFFFFFFFFFF) { return 15; };
    or (v5 != 0x3FF8000000000000) { return 16; };
    or (v6 != 0x4059000000000000) { return 17; };

    return 7;
}
