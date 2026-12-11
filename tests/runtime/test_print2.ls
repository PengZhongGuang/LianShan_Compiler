// tests/runtime/test_print2.ls
// 目的：S8.9 print.ls 全量走平台层后，新增对外符号与 .s 版逐字节等价
//   ls_nprint_uint   ↔ ls_print_uint（无符号十进制，含 2^63、2^64-1）
//   ls_nprint_int_to ↔ ls_print_int_fd（写指定 fd，含 stderr）
//   ls_nprint_strn   ↔ ls_print_str（带长度，不要求 \0）
// 用法：bash tests/runtime/run_diff.sh print
//
// ⚠️ 本文件**不要**自己写 extern ls_print_str —— 连山侧它来自 .s 保留部分，
//    C 侧名字已被 sed 改掉，重复声明会报「返回类型歧义」。换行走 ls_nprint_strn。

module main;

extern ls_bit64 ls_alloc(ls_bit64 n);
extern ls_bit64 ls_arena_init(ls_bit64 n);

extern ls_bit64 ls_nprint_int(ls_bit64 x);
extern ls_bit64 ls_nprint_uint(ls_bit64 x);
extern ls_bit64 ls_nprint_hex(ls_bit64 x);
extern ls_bit64 ls_nprint_int_to(ls_bit64 fd, ls_bit64 x);

ls_bit64 main(){
    ls_arena_init(65536);

    // ---- 无符号十进制 ----
    ls_nprint_uint(0);                     T_nl();
    ls_nprint_uint(1);                     T_nl();
    ls_nprint_uint(9);                     T_nl();
    ls_nprint_uint(10);                    T_nl();
    ls_nprint_uint(4294967295);            T_nl();
    ls_nprint_uint(9223372036854775807);   T_nl();
    // 2^63 与 2^64-1：有符号路径会出错，无符号路径必须正确
    ls_nprint_uint(9223372036854775807 + 1);  T_nl();
    ls_nprint_uint(0 - 1);                    T_nl();

    // ---- 带符号边界（含 INT64_MIN）----
    ls_nprint_int(0 - 9223372036854775807 - 1); T_nl();
    ls_nprint_int(0 - 1);                       T_nl();
    ls_nprint_int(0 - 10);                      T_nl();
    ls_nprint_int(0);                           T_nl();

    // ---- 十六进制边界 ----
    ls_nprint_hex(0 - 1);                  T_nl();
    ls_nprint_hex(9223372036854775807);    T_nl();

    // ---- 写 stderr（2>&1 收集）----
    ls_nprint_int_to(2, 0 - 42);           T_nl();
    ls_nprint_int_to(2, 9223372036854775807); T_nl();
    ls_nprint_int_to(1, 7);                T_nl();

    // ---- 混合长串 ----
    ls_nprint_int(123); ls_nprint_strn(" + ", 3);
    ls_nprint_uint(456); ls_nprint_strn(" = ", 3);
    ls_nprint_int(579); T_nl();
    return 0;
}

// 换行：走 print 适配层（连山字符串字面量不加 \0，所以按「指针 + 长度」写）
extern ls_bit64 ls_nprint_strn(ls_bit64 s, ls_bit64 n);

ls_bit64 T_nl(){
    ls_nprint_strn("\n" + 0, 1);
    return 1;
}
