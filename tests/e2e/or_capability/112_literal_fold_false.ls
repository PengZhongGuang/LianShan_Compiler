// tests/e2e/or_capability/112_literal_fold_false.ls
// 目的：纯字面量 3 < 2 走 else
// 预期输出：0

module main;

extern ls_bit64 ls_print_int(ls_bit64 x);
extern ls_bit64 ls_print_str(ls_bit64 p, ls_bit64 n);

ls_bit64 run() {
    or (3 < 2) { ls_print_int(1); } or (1) { ls_print_int(0); };
    return 0;
}

ls_bit64 main() {
    run();
    return 0;
}
