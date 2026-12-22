// tests/e2e/278_enumerator_expr.ls
// 目的：bitSort 枚举值支持整型常量表达式（2026-11-22 补齐，对齐 C enum）
// 2026-11-24 修订：定「枚举不允许负数」，删掉 -1 / -5 两项，
//   并把 ~0 改为 ~1（避免出现负数）。
// 期望退出码：0
// 期望输出（非负项）：

module main;
extern ls_void ls_print_int:(ls_bit64)x;
extern ls_void ls_print_str:(ls_bit8*)b,(ls_bit64)n;

bitSort E {
    A = 0,
    B = 42,
    C = 0x10,
    D = 1 << 1,
    F = (1 << 1),
    I = D + 1,
    J = (1 << 1) | 4,
    K = 7 & 3,
    L = 1 ^ 3,
    M = 2 * 3 + 4,
    N = 63 >> 2,
    O = 10 % 3,
    P = 255 ^ 1,
    Q = !0,
    R = 1 < 2,
    S = 1 == 1,
    T = 1 && 0,
    U = 0 || 2,
    V,          // 自动递增
    W,          // 自动递增
    X = W + 10, // 引用前项
    Y = (X) + 1,  // 括号里引用前项
    Z,
}

bitSort Z0 { ZA = 9 }

ls_bit64 main:() {
    ls_print_int:((ls_bit64)A); ls_print_str:" ",1;
    ls_print_int:((ls_bit64)B); ls_print_str:" ",1;
    ls_print_int:((ls_bit64)C); ls_print_str:" ",1;
    ls_print_int:((ls_bit64)D); ls_print_str:" ",1;
    ls_print_int:((ls_bit64)F); ls_print_str:" ",1;
    ls_print_int:((ls_bit64)I); ls_print_str:" ",1;
    ls_print_int:((ls_bit64)J); ls_print_str:" ",1;
    ls_print_int:((ls_bit64)K); ls_print_str:" ",1;
    ls_print_int:((ls_bit64)L); ls_print_str:" ",1;
    ls_print_int:((ls_bit64)M); ls_print_str:" ",1;
    ls_print_int:((ls_bit64)N); ls_print_str:" ",1;
    ls_print_int:((ls_bit64)O); ls_print_str:" ",1;
    ls_print_int:((ls_bit64)P); ls_print_str:" ",1;
    ls_print_int:((ls_bit64)Q); ls_print_str:" ",1;
    ls_print_int:((ls_bit64)R); ls_print_str:" ",1;
    ls_print_int:((ls_bit64)S); ls_print_str:" ",1;
    ls_print_int:((ls_bit64)T); ls_print_str:" ",1;
    ls_print_int:((ls_bit64)U); ls_print_str:" ",1;
    ls_print_int:((ls_bit64)V); ls_print_str:" ",1;
    ls_print_int:((ls_bit64)W); ls_print_str:" ",1;
    ls_print_int:((ls_bit64)X); ls_print_str:" ",1;
    ls_print_int:((ls_bit64)Y); ls_print_str:" ",1;
    ls_print_int:((ls_bit64)Z); ls_print_str:" ",1;
    return 0;
}
