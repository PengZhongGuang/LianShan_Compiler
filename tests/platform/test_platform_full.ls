// tests/platform/test_platform_full.ls
// ls_platform 全量功能验证 —— 覆盖生成器产出的所有函数族
//
// 分组：
//   A. 内存操作：memcpy / memmove / memset / memcmp / bzero
//   B. 字节访问：load1 / store1 / loadu16 / loadu32 / storeu32 / storeu64
//   C. 位运算：popcount / clz / ctz / rotl / rotr / bswap64
//   D. 字符串：strlen / strcmp / strncmp / strcpy / strncpy / strchr
//   E. 格式化：u64_to_dec / i64_to_dec / u64_to_hex / u64_to_bin
//   F. 平台标识
//
// 每个断言失败会打印 FAIL 行并把 fails 加 1，最后用退出码反映结果。

module main;

import ls_platform;
import ls_platform_x86_64_macos;

extern ls_bit64 ls_print_str:(ls_bit8 *)s,(ls_bit64)n;
extern ls_bit64 ls_print_int:(ls_bit64)v;
extern ls_bit64 ls_alloc:(ls_bit64)n;
extern ls_bit64 ls_arena_init:(ls_bit64)n;
// 计数器：用 mmap 单独开一页（原先是 ls_arena_base_slot()+4096，
// 依赖已删除的 runtime/arena.s；2026-11-05 起改为平台层 ls_plat_mmap，
// 已在 import ls_platform 里声明，不能再 extern（会返回类型歧义））

// ------------------------------------------------------------
// 断言辅助
// ------------------------------------------------------------
// 连山无模块级可变状态 → 用 arena 里的一格当计数器
ls_bit64 fails_slot:(){
    // PROT_READ|WRITE = 3，MAP_PRIVATE|ANON = 2|4096 = 4098，fd = -1
    return ls_plat_mmap:0, 4096, 3, 4098, (0 - 1), 0;
}

ls_bit64 fails_get:(){
    ls_bit64 *p = fails_slot:;
    return *p;
}

ls_bit64 fails_set:(ls_bit64)v{
    ls_bit64 *p = fails_slot:;
    *p = v;
    return 0;
}

ls_bit64 nz:(ls_bit64)b{
    ls_bit64 r = 0;
    or (b != 0) { r = 1; };
    return r;
}

ls_bit64 fail_one:(ls_bit64)id,(ls_bit64)got,(ls_bit64)want{
    ls_print_str:"FAIL #", 6;
    ls_print_int:id;
    ls_print_str:" got=", 5;
    ls_print_int:got;
    ls_print_str:" want=", 6;
    ls_print_int:want;
    ls_print_str:"\n", 1;
    /* ★ 2026-12-07 新铁律：实参里禁止嵌套调用 → 先存变量再传 */
    ls_bit64 nf = fails_get:;
    fails_set:(nf + 1);
    return 1;
}

ls_bit64 check:(ls_bit64)id,(ls_bit64)got,(ls_bit64)want{
    ls_bit64 ok = 0;
    or (got == want) { ok = 1; };
    or (ok == 0) { fail_one:id, got, want; };
    return ok;
}

// ------------------------------------------------------------
// A. 内存操作
// ------------------------------------------------------------
ls_bit64 test_mem:(){
    ls_bit64 a = ls_alloc:64;
    ls_bit64 b = ls_alloc:64;
    ls_plat_memset:a, 65, 32;            // 32 个 'A'
    ls_plat_memcpy:b, a, 32;

    ls_bit64 cv1 = ls_plat_load1:a;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:101, cv1, 65;
    ls_bit64 cv2 = ls_plat_load1:b;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:102, cv2, 65;
    ls_bit64 cv3 = ls_plat_load1:(b + 31);   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:103, cv3, 65;

    // memcmp 相同
    ls_bit64 cv4 = ls_plat_memcmp:a, b, 32;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:110, cv4, 0;
    // memcmp 不同：b[5] 改成 'B'
    ls_plat_store1:(b + 5), 66;
    /* ★ 2026-12-07 新铁律：实参里禁止嵌套调用 → 先存变量 */
    ls_bit64 m5 = ls_plat_memcmp:a, b, 32;
    ls_bit64 cv5 = nz:m5;
    check:111, cv5, 1;
    ls_bit64 cv6 = ls_plat_memcmp:a, b, 5;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:112, cv6, 0;   // 前 5 字节仍相同

    // memset 尾字节
    ls_bit64 c = ls_alloc:64;
    ls_plat_memset:c, 90, 13;            // 13 个 'Z'（1 个字 + 5 尾字节）
    ls_bit64 cv7 = ls_plat_load1:c;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:120, cv7, 90;
    ls_bit64 cv8 = ls_plat_load1:(c + 7);   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:121, cv8, 90;
    ls_bit64 cv9 = ls_plat_load1:(c + 8);   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:122, cv9, 90;
    ls_bit64 cv10 = ls_plat_load1:(c + 12);   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:123, cv10, 90;

    // bzero
    ls_plat_bzero:c, 13;
    ls_bit64 cv11 = ls_plat_load1:(c + 12);   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:130, cv11, 0;

    // memmove 重叠
    ls_bit64 d = ls_alloc:64;
    ls_bit64 i = 0;
    loop (; i < 8 ; ; ;) {
        ls_plat_store1:(d + i), (48 + i);    // "01234567"
        i = i + 1;
    };
    ls_plat_memmove:(d + 2), d, 6;         // -> "01012345"
    ls_bit64 cv12 = ls_plat_load1:(d + 0);   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:140, cv12, 48;   // '0'
    ls_bit64 cv13 = ls_plat_load1:(d + 2);   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:141, cv13, 48;   // '0'
    ls_bit64 cv14 = ls_plat_load1:(d + 3);   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:142, cv14, 49;   // '1'
    ls_bit64 cv15 = ls_plat_load1:(d + 7);   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:143, cv15, 53;   // '5'
    return 0;
}

// ------------------------------------------------------------
// B. 字节访问
// ------------------------------------------------------------
ls_bit64 test_bytes:(){
    ls_bit64 p = ls_alloc:64;
    ls_plat_memset:p, 0, 64;

    ls_plat_store1:p, 0x12;
    ls_plat_store1:(p + 1), 0x34;
    ls_plat_store1:(p + 2), 0x56;
    ls_plat_store1:(p + 3), 0x78;

    ls_bit64 cv16 = ls_plat_load1:p;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:201, cv16, 0x12;
    ls_bit64 cv17 = ls_plat_load1:(p + 3);   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:202, cv17, 0x78;
    ls_bit64 cv18 = ls_plat_loadu16:p;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:203, cv18, 0x3412;
    ls_bit64 cv19 = ls_plat_loadu32:p;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:204, cv19, 0x78563412;

    ls_plat_storeu32:(p + 8), 0xDEADBEEF;
    ls_bit64 cv20 = ls_plat_load1:(p + 8);   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:210, cv20, 0xEF;
    ls_bit64 cv21 = ls_plat_load1:(p + 9);   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:211, cv21, 0xBE;
    ls_bit64 cv22 = ls_plat_load1:(p + 10);   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:212, cv22, 0xAD;
    ls_bit64 cv23 = ls_plat_load1:(p + 11);   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:213, cv23, 0xDE;

    ls_plat_storeu64:(p + 16), 0x0102030405060708;
    ls_bit64 cv24 = ls_plat_load1:(p + 16);   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:220, cv24, 0x08;
    ls_bit64 cv25 = ls_plat_load1:(p + 23);   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:221, cv25, 0x01;
    ls_bit64 cv26 = ls_plat_loadu64:(p + 16);   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:222, cv26, 0x0102030405060708;

    // store1 不应破坏相邻字节
    ls_plat_store1:(p + 1), 0xFF;
    ls_bit64 cv27 = ls_plat_load1:p;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:230, cv27, 0x12;
    ls_bit64 cv28 = ls_plat_load1:(p + 1);   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:231, cv28, 0xFF;
    ls_bit64 cv29 = ls_plat_load1:(p + 2);   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:232, cv29, 0x56;
    return 0;
}

// ------------------------------------------------------------
// C. 位运算
// ------------------------------------------------------------
ls_bit64 test_bits:(){
    ls_bit64 cv30 = ls_plat_popcount:0;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:301, cv30, 0;
    ls_bit64 cv31 = ls_plat_popcount:1;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:302, cv31, 1;
    ls_bit64 cv32 = ls_plat_popcount:255;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:303, cv32, 8;
    ls_bit64 cv33 = ls_plat_popcount:0xFFFFFFFFFFFFFFFF;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:304, cv33, 64;

    ls_bit64 cv34 = ls_plat_clz:1;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:310, cv34, 63;
    ls_bit64 cv35 = ls_plat_clz:0;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:311, cv35, 64;
    ls_bit64 cv36 = ls_plat_clz:0x8000000000000000;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:312, cv36, 0;

    ls_bit64 cv37 = ls_plat_ctz:1;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:320, cv37, 0;
    ls_bit64 cv38 = ls_plat_ctz:0;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:321, cv38, 64;
    ls_bit64 cv39 = ls_plat_ctz:0x8000000000000000;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:322, cv39, 63;
    ls_bit64 cv40 = ls_plat_ctz:256;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:323, cv40, 8;

    ls_bit64 cv41 = ls_plat_rotl:1, 1;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:330, cv41, 2;
    ls_bit64 cv42 = ls_plat_rotl:1, 63;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:331, cv42, 0x8000000000000000;
    ls_bit64 cv43 = ls_plat_rotr:1, 1;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:332, cv43, 0x8000000000000000;
    ls_bit64 cv44 = ls_plat_rotr:2, 1;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:333, cv44, 1;

    ls_bit64 cv45 = ls_plat_bswap64:0x0102030405060708;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:340, cv45, 0x0807060504030201;
    return 0;
}

// ------------------------------------------------------------
// D. 字符串
// ------------------------------------------------------------
ls_bit64 test_str:(){
    ls_bit64 s1 = ls_alloc:64;
    ls_bit64 s2 = ls_alloc:64;

    ls_bit64 _s1_str = "hello";
    ls_plat_strcpy:s1, _s1_str;
    ls_bit64 cv46 = ls_plat_strlen:s1;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:401, cv46, 5;
    ls_bit64 cv47 = ls_plat_load1:(s1 + 5);   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:402, cv47, 0;

    ls_bit64 _s2_str = "hello";
    ls_plat_strcpy:s2, _s2_str;
    ls_bit64 cv48 = ls_plat_strcmp:s1, s2;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:410, cv48, 0;

    ls_bit64 _s2_str1 = "hellp";
    ls_plat_strcpy:s2, _s2_str1;
    ls_bit64 cv49 = ls_plat_strcmp:s1, s2;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:411, cv49, (0 - 1);
    ls_bit64 cv50 = ls_plat_strncmp:s1, s2, 4;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:412, cv50, 0;

    ls_bit64 _s2_str2 = "abc";
    ls_plat_strcpy:s2, _s2_str2;
    ls_bit64 cv51 = ls_plat_strcmp:s1, s2;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:413, cv51, 1;

    // strncpy 不回填
    ls_bit64 s3 = ls_alloc:64;
    ls_bit64 _s3_str = "ab";
    ls_plat_strncpy:s3, _s3_str, 5;
    ls_bit64 cv52 = ls_plat_load1:s3;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:420, cv52, 97;
    ls_bit64 cv53 = ls_plat_load1:(s3 + 1);   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:421, cv53, 98;
    ls_bit64 cv54 = ls_plat_load1:(s3 + 2);   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:422, cv54, 0;

    // strchr
    ls_plat_strcpy:s1, _s1_str;
    ls_bit64 hit = ls_plat_strchr:s1, 108;   // 'l'
    check:430, (hit - s1), 2;
    ls_bit64 cv55 = ls_plat_strchr:s1, 122;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:431, cv55, 0;   // 'z' 找不到
    /* ★ 2026-12-07：实参禁止嵌套调用 → 先存变量 */
    ls_bit64 tmp1 = ls_plat_strchr:s1, 0;
    ls_bit64 cv56 = nz:tmp1;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:432, cv56, 1;   // 找 \0 应找到
    return 0;
}

// ------------------------------------------------------------
// E. 格式化
// ------------------------------------------------------------
ls_bit64 str_at:(ls_bit64)s,(ls_bit64)i{
    return ls_plat_load1:(s + i);
}

ls_bit64 test_fmt:(){
    ls_bit64 buf = ls_alloc:128;

    ls_bit64 cv57 = ls_plat_u64_to_dec:buf, 0;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:501, cv57, 1;
    ls_bit64 cv58 = str_at:buf, 0;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:502, cv58, 48;

    ls_bit64 cv59 = ls_plat_u64_to_dec:buf, 12345;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:510, cv59, 5;
    ls_bit64 cv60 = str_at:buf, 0;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:511, cv60, 49;
    ls_bit64 cv61 = str_at:buf, 4;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:512, cv61, 53;
    ls_bit64 cv62 = str_at:buf, 5;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:513, cv62, 0;

    ls_bit64 cv63 = ls_plat_i64_to_dec:buf, (0 - 42);   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:520, cv63, 3;
    ls_bit64 cv64 = str_at:buf, 0;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:521, cv64, 45;
    ls_bit64 cv65 = str_at:buf, 1;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:522, cv65, 52;
    ls_bit64 cv66 = str_at:buf, 2;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:523, cv66, 50;

    ls_bit64 cv67 = ls_plat_u64_to_hex:buf, 0xDEADBEEF;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:530, cv67, 16;
    ls_bit64 cv68 = str_at:buf, 0;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:531, cv68, 48;   // '0'
    ls_bit64 cv69 = str_at:buf, 8;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:532, cv69, 100;   // 'd'
    ls_bit64 cv70 = str_at:buf, 15;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:533, cv70, 102;   // 'f'
    ls_bit64 cv71 = str_at:buf, 16;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:534, cv71, 0;

    ls_bit64 cv72 = ls_plat_u64_to_bin:buf, 5;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:540, cv72, 64;
    ls_bit64 cv73 = str_at:buf, 61;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:541, cv73, 49;
    ls_bit64 cv74 = str_at:buf, 62;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:542, cv74, 48;
    ls_bit64 cv75 = str_at:buf, 63;   /* ★ 2026-12-07：实参禁止嵌套调用 */
    check:543, cv75, 49;
    return 0;
}

// ------------------------------------------------------------
ls_bit64 main:(){
    ls_arena_init:262144;
    ls_print_str:"=== ls_platform 全量验证 ===\n", 33;

    fails_set:0;
    test_mem:;
    test_bytes:;
    test_bits:;
    test_str:;
    test_fmt:;

    ls_print_str:"fails = ", 8;
    /* ★ 2026-12-07：实参禁止嵌套调用 */
    ls_bit64 nfails = fails_get:;
    ls_print_int:nfails;
    ls_print_str:"\n", 1;
    or (nfails == 0) {
        ls_print_str:"ALL PASS\n", 9;
    };
    return nfails;
}
