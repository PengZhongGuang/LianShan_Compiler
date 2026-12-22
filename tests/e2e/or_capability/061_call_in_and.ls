// tests/e2e/or_capability/061_call_in_and.ls
// 目的：函数调用在 && 中
// 预期输出：1

module main;

extern ls_void ls_print_int:(ls_bit64)x;
extern ls_void ls_print_str:(ls_bit64)p,n:(ls_bit64)n;

ls_bit64 inc:(ls_bit64)v { return v + 1; }

ls_bit64 run:() {
    ls_bit64 a = 1;
    ls_bit64 b = 2;
    ls_bit64 r = inc:a;
    or (r == 2 && b == 2) { ls_print_int:1; };
    return 0;
}

ls_bit64 main:() {
    run:;
    return 0;
}
