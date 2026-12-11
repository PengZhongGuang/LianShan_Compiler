// tests/e2e/or_capability/070_short_and.ls
// 目的：a==1 为假 → bump 不执行
// 预期输出：0

module main;

extern ls_bit64 ls_print_int(ls_bit64 x);
extern ls_bit64 ls_print_str(ls_bit64 p, ls_bit64 n);

ls_bit64 g = 0;

ls_bit64 bump(ls_bit64 v) { g = g + 1; return v; }

ls_bit64 run() {
    ls_bit64 a = 0;
    // 2026-11-13：禁空块（d69056a），改用变量接收判定结果；
    // 表达式内 && 同样短路，bump(1) 只在 a==1 时执行。
    ls_bit64 short_hit = (a == 1 && bump(1) == 1);
    ls_print_int(g);
    return 0;
}

ls_bit64 main() {
    run();
    return 0;
}
