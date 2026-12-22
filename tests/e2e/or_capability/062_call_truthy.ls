// tests/e2e/or_capability/062_call_truthy.ls
// 目的：非零返回值当真值（须 open 才能被当 truthy 使用）
// 预期输出：1

module main;

extern ls_void ls_print_int:(ls_bit64)x;
extern ls_void ls_print_str:(ls_bit64)p,n:(ls_bit64)n;

ls_bit64 zero:(ls_bit64)v { return 0; }

ls_bit64 run:() {
    ls_bit64 a = 1;
    ls_bit64 r = zero:a;
    or (r == 0) { ls_print_int:1; };
    return 0;
}

ls_bit64 main:() {
    run:;
    return 0;
}
