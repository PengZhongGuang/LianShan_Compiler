// 测试：浮点调用 C 标准库 math 函数（与 gcc/libm 对拍）
// 期望退出码：42
//
// 覆盖点：连山 extern 直接调 libm，验证 ABI 正确（double 走 xmm0/xmm1，返回 xmm0）
//   sqrt / floor / fabs / fmod / pow 五个函数
//
// ===== C 语言基准（gcc -lm，已实测）=====
//   sqrt(144.0)      = 12
//   sqrt(2.0)        = 1.4142135623730951
//   floor(7.9)       = 7
//   floor(-7.1)      = -8
//   fabs(-3.25)      = 3.25
//   fmod(17.0,5.0)   = 2
//   pow(2.0,10.0)    = 1024
//
// 检验方式：每个结果转整数（F2I 截断）后累加，与 C 基准算出的整数和对齐
//   12 + 1 + 7 + (-8) + 3 + 2 + 1024 = 1041
//   为便于退出码（0-255），拆成两段比较

module main;

extern ls_bit1_bit11_bit52 sqrt:(ls_bit1_bit11_bit52)x;
extern ls_bit1_bit11_bit52 floor:(ls_bit1_bit11_bit52)x;
extern ls_bit1_bit11_bit52 fabs:(ls_bit1_bit11_bit52)x;
extern ls_bit1_bit11_bit52 fmod:(ls_bit1_bit11_bit52)a,b:(ls_bit1_bit11_bit52)b;
extern ls_bit1_bit11_bit52 pow:(ls_bit1_bit11_bit52)a,b:(ls_bit1_bit11_bit52)b;

ls_bit64 main:(){
    ls_bit64 a = sqrt:144.0;        /* 12 */
    ls_bit64 b = sqrt:2.0;          /* 1 (截断) */
    ls_bit64 c = floor:7.9;         /* 7 */
    ls_bit64 d = floor:(0.0 - 7.1);   /* -8 */
    ls_bit64 e = fabs:(0.0 - 3.25);   /* 3 */
    ls_bit64 f = fmod:17.0,b:5.0;    /* 2 */
    ls_bit64 g = pow:2.0,b:10.0;     /* 1024 */

    /* 前六项和 = 12+1+7-8+3+2 = 17 */
    ls_bit64 sum1 = a + b + c + d + e + f;

    or (sum1 == 17) {
        or (g == 1024) {
            return 42;
        } or (1) {
            return 2;
        };
    } or (1) {
        return 1;
    };
}
