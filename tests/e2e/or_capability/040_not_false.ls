// tests/e2e/or_capability/040_not_false.ls
// 目的：!0 为真
// 预期输出：1

module main;

extern ls_bit64 ls_print_int(ls_bit64 x);
extern ls_bit64 ls_print_str(ls_bit64 p, ls_bit64 n);

ls_bit64 run() {
    ls_bit64 a = 0;
    or (!a) { ls_print_int(1); };
    return 0;
}

ls_bit64 main() {
    run();
    return 0;
}
