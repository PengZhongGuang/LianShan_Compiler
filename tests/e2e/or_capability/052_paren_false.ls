// tests/e2e/or_capability/052_paren_false.ls
// 目的：同上去 c=0
// 预期输出：0

module main;

extern ls_bit64 ls_print_int(ls_bit64 x);
extern ls_bit64 ls_print_str(ls_bit64 p, ls_bit64 n);

ls_bit64 run() {
    ls_bit64 a = 1;
    ls_bit64 b = 0;
    ls_bit64 c = 0;
    or ((a == 1 || b == 1) && c == 1) { ls_print_int(1); } or (1) { ls_print_int(0); };
    return 0;
}

ls_bit64 main() {
    run();
    return 0;
}
