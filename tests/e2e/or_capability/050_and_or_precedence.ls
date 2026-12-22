// tests/e2e/or_capability/050_and_or_precedence.ls
// 目的：a==1 || b==1 && c==1：&& 优先
// 预期输出：1

module main;

extern ls_void ls_print_int:(ls_bit64)x;
extern ls_void ls_print_str:(ls_bit64)p,n:(ls_bit64)n;

ls_bit64 run:() {
    ls_bit64 a = 0;
    ls_bit64 b = 1;
    ls_bit64 c = 1;
    or (a == 1 || b == 1 && c == 1) { ls_print_int:1; };
    return 0;
}

ls_bit64 main:() {
    run:;
    return 0;
}
