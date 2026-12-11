// tests/e2e/or_capability/007_cmp_false.ls
// 目的：a == 4 不成立，走 else。注意 4 不能大于 255 后的退出码问题，用打印
// 预期输出：0

module main;

extern ls_bit64 ls_print_int(ls_bit64 x);
extern ls_bit64 ls_print_str(ls_bit64 p, ls_bit64 n);

ls_bit64 run() {
    ls_bit64 a = 3;
    or (a == 4) { ls_print_int(1); } or (1) { ls_print_int(0); };
    return 0;
}

ls_bit64 main() {
    run();
    return 0;
}
