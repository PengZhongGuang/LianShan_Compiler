// tests/e2e/or_capability/024_and_four.ls
// 目的：四重 &&
// 预期输出：1

module main;

extern ls_bit64 ls_print_int(ls_bit64 x);
extern ls_bit64 ls_print_str(ls_bit64 p, ls_bit64 n);

ls_bit64 run() {
    ls_bit64 a = 1;
    ls_bit64 b = 2;
    ls_bit64 c = 3;
    ls_bit64 d = 4;
    or (a == 1 && b == 2 && c == 3 && d == 4) { ls_print_int(1); };
    return 0;
}

ls_bit64 main() {
    run();
    return 0;
}
