// tests/runtime/test_string.ls
// 目的：ls_strlen / ls_strcmp / ls_strncmp / ls_char_at / ls_strcpy / ls_strncpy
//       行为对照（C 版 runtime/string.s vs 连山版 src/runtime_ls/string.ls）
// 用法：bash tests/runtime/run_diff.sh string
// 期望：两侧输出逐字节一致（退出码 0）

module main;

extern ls_bit64 ls_alloc(ls_bit64 n);
extern ls_bit64 ls_arena_init(ls_bit64 n);
extern ls_bit64 ls_strlen(ls_bit64 s);
extern ls_bit64 ls_strcmp(ls_bit64 a, ls_bit64 b);
extern ls_bit64 ls_strncmp(ls_bit64 a, ls_bit64 b, ls_bit64 n);
extern ls_bit64 ls_char_at(ls_bit64 s, ls_bit64 i);
extern ls_bit64 ls_strcpy(ls_bit64 dst, ls_bit64 src);
extern ls_bit64 ls_strncpy(ls_bit64 dst, ls_bit64 src, ls_bit64 n);
extern ls_bit64 ls_print_int(ls_bit64 x);
extern ls_bit64 ls_print_ln();

// 符号函数：把结果归一到 -1 / 0 / 1，跨平台差异不影响对照
ls_bit64 sgn(ls_bit64 x){
    or (x > 0) { return 1; };
    or (x < 0) { return -1; };
    return 0;
}

// 把字符串内容折叠成一个整数（逐字节 31 进制）
ls_bit64 fold(ls_bit64 s, ls_bit64 n){
    ls_bit64 i = 0;
    ls_bit64 acc = 0;
    loop (; i < n ; ; ;) {
        acc = acc * 31 + ls_char_at(s, i);
        i = i + 1;
    };
    return acc;
}

ls_bit64 main(){
    ls_arena_init(65536);

    // ---- strlen ----
    ls_print_int(ls_strlen(""));
    ls_print_ln();
    ls_print_int(ls_strlen("a"));
    ls_print_ln();
    ls_print_int(ls_strlen("hello world"));
    ls_print_ln();
    ls_print_int(ls_strlen("0123456789abcdefg"));   // 17，跨字边界
    ls_print_ln();

    // ---- char_at ----
    ls_print_int(ls_char_at("hello", 0));
    ls_print_ln();
    ls_print_int(ls_char_at("hello", 4));
    ls_print_ln();
    ls_print_int(ls_char_at("hello", 5));           // \0
    ls_print_ln();
    ls_print_int(ls_char_at("0123456789abcdefg", 9)); // 跨字边界
    ls_print_ln();

    // ---- strcmp ----
    ls_print_int(sgn(ls_strcmp("abc", "abc")));
    ls_print_ln();
    ls_print_int(sgn(ls_strcmp("abc", "abd")));
    ls_print_ln();
    ls_print_int(sgn(ls_strcmp("abd", "abc")));
    ls_print_ln();
    ls_print_int(sgn(ls_strcmp("ab", "abc")));
    ls_print_ln();
    ls_print_int(sgn(ls_strcmp("abc", "ab")));
    ls_print_ln();
    ls_print_int(sgn(ls_strcmp("", "")));
    ls_print_ln();
    ls_print_int(sgn(ls_strcmp("", "a")));
    ls_print_ln();

    // ---- strncmp ----
    ls_print_int(sgn(ls_strncmp("abcdef", "abcxyz", 3)));
    ls_print_ln();
    ls_print_int(sgn(ls_strncmp("abcdef", "abcxyz", 4)));
    ls_print_ln();
    ls_print_int(sgn(ls_strncmp("abc", "abd", 0)));
    ls_print_ln();
    ls_print_int(sgn(ls_strncmp("ab", "abc", 5)));   // 遇 \0 停 → 相等
    ls_print_ln();

    // ---- strcpy ----
    ls_bit64 d1 = ls_alloc(64);
    ls_bit64 r1 = ls_strcpy(d1, "hello");
    ls_print_int(r1 - d1);
    ls_print_int(ls_strlen(d1));
    ls_print_int(fold(d1, 5));
    ls_print_ln();

    // ---- strncpy ----
    ls_bit64 d2 = ls_alloc(64);
    ls_bit64 r2 = ls_strncpy(d2, "abcdef", 3);
    ls_print_int(r2 - d2);
    ls_print_int(ls_strlen(d2));   // .s 版不补 0，这里先看实际行为
    ls_print_ln();

    // strncpy 源比 n 短：遇 \0 停，返回 dst
    ls_bit64 d3 = ls_alloc(64);
    ls_strncpy(d3, "ab", 9);
    ls_print_int(ls_strlen(d3));
    ls_print_int(fold(d3, 2));
    ls_print_ln();

    // ---- 综合：strcpy 后 strcmp 应为 0 ----
    ls_bit64 d4 = ls_alloc(64);
    ls_strcpy(d4, "0123456789abcdefg");
    ls_print_int(sgn(ls_strcmp(d4, "0123456789abcdefg")));
    ls_print_int(ls_strlen(d4));
    ls_print_ln();
    return 0;
}
