// tests/runtime/test_args.ls
// 目的：ls_argv_at 行为对照（C 版 runtime/args.s vs 连山版 src/runtime_ls/args.ls）
// 用法：bash tests/runtime/run_diff.sh args
// 期望：两侧输出逐字节一致（退出码 0）
// 注意：不依赖 argv 内容（两侧程序路径不同），只打印长度和字符码

module main;

extern ls_bit64 ls_argv_at(ls_bit64 argv, ls_bit64 i);
extern ls_bit64 ls_strlen(ls_bit64 s);
extern ls_bit64 ls_char_at(ls_bit64 s, ls_bit64 i);
extern ls_bit64 ls_print_int(ls_bit64 x);
extern ls_bit64 ls_print_ln();

// 只取 argv[0] 的文件名部分长度（去掉目录），与路径无关
ls_bit64 base_len(ls_bit64 s){
    ls_bit64 n = ls_strlen(s);
    ls_bit64 i = n;
    loop (; i > 0 ; ; ;) {
        i = i - 1;
        ls_bit64 c = ls_char_at(s, i);
        or (c == 47) { return n - i - 1; };   /* 47 = '/' */
    };
    return n;
}

ls_bit64 main(ls_bit64 argc, ls_bit64 argv){
    // argc 至少 1
    ls_print_int(sgn_pos(argc));
    ls_print_ln();

    // argv[0] 的文件名长度应 > 0
    ls_bit64 p0 = ls_argv_at(argv, 0);
    ls_print_int(sgn_pos(base_len(p0)));
    ls_print_ln();

    // argv[i] 非空指针（i < argc）
    ls_print_int(sgn_pos(ls_argv_at(argv, 0)));
    ls_print_ln();

    // argv[0] 与 argv[1] 应不同（args 里传了额外参数）
    ls_bit64 p1 = ls_argv_at(argv, 1);
    or (p0 == p1) { ls_print_int(1); };
    or (p0 != p1) { ls_print_int(0); };
    ls_print_ln();

    // 读 argv[1] 首字符
    ls_print_int(ls_char_at(p1, 0));
    ls_print_ln();
    return 0;
}

ls_bit64 sgn_pos(ls_bit64 x){
    or (x > 0) { return 1; };
    return 0;
}
