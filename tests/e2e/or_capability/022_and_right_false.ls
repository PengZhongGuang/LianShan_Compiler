// tests/e2e/or_capability/022_and_right_false.ls
// 目的：右边假
// 预期输出：0

module main;

extern ls_bit64 ls_print_int(ls_bit64 x);
extern ls_bit64 ls_print_str(ls_bit64 p, ls_bit64 n);

ls_bit64 run() {
    ls_bit64 a = 1;
    ls_bit64 b = 3;
    or (a == 1 && b == 2) { ls_print_int(1); } or (1) { ls_print_int(0); };
    return 0;
}

ls_bit64 main() {
    run();
    return 0;
}
