// tests/runtime/test_string3.ls
// 目的：S8.9 版 string.ls（改为走 ls_platform + 新增 strcat）与 .s 版逐字节等价
//   覆盖：strlen / strcmp / strncmp / char_at / strcpy / strncpy / strcat
//   约束：**只依赖 string 模块自身**——run_diff.sh 里 string 只替换该模块，
//        不能借用 print 的 ls_nprint_*（否则 C 侧 .o 与连山版替换互相打架）。
//        所以打印走 ls_print_int / ls_print_str（两侧都由 runtime 提供）。
// 用法：bash tests/runtime/run_diff.sh string

module main;

extern ls_bit64 ls_alloc(ls_bit64 n);
extern ls_bit64 ls_arena_init(ls_bit64 n);

extern ls_bit64 ls_strlen(ls_bit64 s);
extern ls_bit64 ls_strcmp(ls_bit64 a, ls_bit64 b);
extern ls_bit64 ls_strncmp(ls_bit64 a, ls_bit64 b, ls_bit64 n);
extern ls_bit64 ls_char_at(ls_bit64 s, ls_bit64 i);
extern ls_bit64 ls_strcpy(ls_bit64 d, ls_bit64 s);
extern ls_bit64 ls_strncpy(ls_bit64 d, ls_bit64 s, ls_bit64 n);
extern ls_bit64 ls_strcat(ls_bit64 a, ls_bit64 b);

extern ls_bit64 ls_print_int(ls_bit64 x);
extern ls_bit64 ls_print_str(ls_bit64 p, ls_bit64 n);

ls_bit64 main(){
    ls_arena_init(65536);

    // ---- strlen ----
    ls_print_int(ls_strlen(""));             T_nl();
    ls_print_int(ls_strlen("a"));            T_nl();
    ls_print_int(ls_strlen("hello"));        T_nl();
    ls_print_int(ls_strlen("hello world"));  T_nl();

    // ---- char_at ----
    ls_print_int(ls_char_at("abc", 0));      T_nl();
    ls_print_int(ls_char_at("abc", 2));      T_nl();
    ls_print_int(ls_char_at("abc", 3));      T_nl();   // '\0'

    // ---- strcmp（只比符号）----
    ls_print_int(sign(ls_strcmp("", "")));         T_nl();
    ls_print_int(sign(ls_strcmp("abc", "abc")));   T_nl();
    ls_print_int(sign(ls_strcmp("abc", "abd")));   T_nl();
    ls_print_int(sign(ls_strcmp("abd", "abc")));   T_nl();
    ls_print_int(sign(ls_strcmp("ab", "abc")));    T_nl();
    ls_print_int(sign(ls_strcmp("abc", "ab")));    T_nl();
    ls_print_int(sign(ls_strcmp("a", "b")));       T_nl();

    // ---- strncmp ----
    ls_print_int(sign(ls_strncmp("abc", "abd", 2)));   T_nl();
    ls_print_int(sign(ls_strncmp("abc", "abd", 3)));   T_nl();
    ls_print_int(sign(ls_strncmp("abc", "abd", 0)));   T_nl();
    ls_print_int(sign(ls_strncmp("abc", "abc", 99)));  T_nl();
    ls_print_int(sign(ls_strncmp("abcX", "abc", 99))); T_nl();

    // ---- strcpy（连 \0 一起复制）----
    ls_bit64 a = ls_alloc(64);
    ls_bit64 b = ls_alloc(64);
    ls_strcpy(a, "hello");
    ls_print_str(a, ls_strlen(a));            T_nl();
    ls_print_int(ls_char_at(a, 5));           T_nl();   // '\0'

    // ---- strncpy（与 .s 版一致：遇 \0 即停，不补 0）----
    ls_strcpy(b, "XXXXXXXXXX");
    ls_strncpy(b, "abc", 5);
    ls_print_str(b, 10);                      T_nl();   // "abcXXXXXXX"
    ls_strcpy(b, "XXXXXXXXXX");
    ls_strncpy(b, "abcdefgh", 3);
    ls_print_str(b, 10);                      T_nl();   // "abcXXXXXXX"
    ls_strcpy(b, "XXXXXXXXXX");
    ls_strncpy(b, "ab", 0);
    ls_print_str(b, 10);                      T_nl();   // 全 X

    // ---- strcat ----
    ls_bit64 c = ls_strcat("abc", "def");
    ls_print_str(c, ls_strlen(c));            T_nl();
    ls_print_int(ls_strlen(c));               T_nl();
    ls_bit64 d = ls_strcat("", "");
    ls_print_int(ls_strlen(d));               T_nl();
    ls_bit64 e = ls_strcat("x", "");
    ls_print_int(ls_strlen(e));               T_nl();
    ls_bit64 f = ls_strcat("", "yz");
    ls_print_str(f, ls_strlen(f));            T_nl();
    return 0;
}

// 三值比较：负数 → -1
ls_bit64 sign(ls_bit64 v){
    or (v < 0) { return 0 - 1; };
    or (v > 0) { return 1; };
    return 0;
}

// 换行：连山字符串字面量不加 \0，按「指针 + 长度」写 1 字节
ls_bit64 T_nl(){
    ls_print_str("\n" + 0, 1);
    return 1;
}
