// tests/e2e/or_capability/092_div_mod.ls
// 目的：a / 2 == 1 && a % 2 == 1
// 预期输出：1

module main;

extern ls_void ls_print_int:(ls_bit64)x;
extern ls_void ls_print_str:(ls_bit64)p,n:(ls_bit64)n;

ls_bit64 run:() {
    ls_bit64 a = 3;
    or (a / 2 == 1 && a % 2 == 1) { ls_print_int:1; };
    return 0;
}

ls_bit64 main:() {
    run:;
    return 0;
}
