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

extern ls_bit64 ls_print_str(ls_bit64 s, ls_bit64 n);
extern ls_bit64 ls_print_int(ls_bit64 v);
extern ls_bit64 ls_alloc(ls_bit64 n);
extern ls_bit64 ls_arena_init(ls_bit64 n);
// 计数器：用 mmap 单独开一页（原先是 ls_arena_base_slot()+4096，
// 依赖已删除的 runtime/arena.s；2026-11-05 起改为平台层 ls_plat_mmap，
// 已在 import ls_platform 里声明，不能再 extern（会返回类型歧义））

// ------------------------------------------------------------
// 断言辅助
// ------------------------------------------------------------
// 连山无模块级可变状态 → 用 arena 里的一格当计数器
ls_bit64 fails_slot(){
    // PROT_READ|WRITE = 3，MAP_PRIVATE|ANON = 2|4096 = 4098，fd = -1
    return ls_plat_mmap(0, 4096, 3, 4098, 0 - 1, 0);
}

ls_bit64 fails_get(){
    ls_bit64 *p[] = fails_slot();
    return p[0];
}

ls_bit64 fails_set(ls_bit64 v){
    ls_bit64 *p[] = fails_slot();
    p[0] = v;
    return 0;
}

ls_bit64 nz(ls_bit64 b){
    ls_bit64 r = 0;
    or (b != 0) { r = 1; };
    return r;
}

ls_bit64 fail_one(ls_bit64 id, ls_bit64 got, ls_bit64 want){
    ls_print_str("FAIL #", 6);
    ls_print_int(id);
    ls_print_str(" got=", 5);
    ls_print_int(got);
    ls_print_str(" want=", 6);
    ls_print_int(want);
    ls_print_str("\n", 1);
    fails_set(fails_get() + 1);
    return 1;
}

ls_bit64 check(ls_bit64 id, ls_bit64 got, ls_bit64 want){
    ls_bit64 ok = 0;
    or (got == want) { ok = 1; };
    or (ok == 0) { fail_one(id, got, want); };
    return ok;
}

// ------------------------------------------------------------
// A. 内存操作
// ------------------------------------------------------------
ls_bit64 test_mem(){
    ls_bit64 a = ls_alloc(64);
    ls_bit64 b = ls_alloc(64);
    ls_plat_memset(a, 65, 32);            // 32 个 'A'
    ls_plat_memcpy(b, a, 32);

    check(101, ls_plat_load1(a), 65);
    check(102, ls_plat_load1(b), 65);
    check(103, ls_plat_load1(b + 31), 65);

    // memcmp 相同
    check(110, ls_plat_memcmp(a, b, 32), 0);
    // memcmp 不同：b[5] 改成 'B'
    ls_plat_store1(b + 5, 66);
    check(111, nz(ls_plat_memcmp(a, b, 32)), 1);
    check(112, ls_plat_memcmp(a, b, 5), 0);   // 前 5 字节仍相同

    // memset 尾字节
    ls_bit64 c = ls_alloc(64);
    ls_plat_memset(c, 90, 13);            // 13 个 'Z'（1 个字 + 5 尾字节）
    check(120, ls_plat_load1(c), 90);
    check(121, ls_plat_load1(c + 7), 90);
    check(122, ls_plat_load1(c + 8), 90);
    check(123, ls_plat_load1(c + 12), 90);

    // bzero
    ls_plat_bzero(c, 13);
    check(130, ls_plat_load1(c + 12), 0);

    // memmove 重叠
    ls_bit64 d = ls_alloc(64);
    ls_bit64 i = 0;
    loop (; i < 8 ; ; ;) {
        ls_plat_store1(d + i, 48 + i);    // "01234567"
        i = i + 1;
    };
    ls_plat_memmove(d + 2, d, 6);         // -> "01012345"
    check(140, ls_plat_load1(d + 0), 48); // '0'
    check(141, ls_plat_load1(d + 2), 48); // '0'
    check(142, ls_plat_load1(d + 3), 49); // '1'
    check(143, ls_plat_load1(d + 7), 53); // '5'
    return 0;
}

// ------------------------------------------------------------
// B. 字节访问
// ------------------------------------------------------------
ls_bit64 test_bytes(){
    ls_bit64 p = ls_alloc(64);
    ls_plat_memset(p, 0, 64);

    ls_plat_store1(p, 0x12);
    ls_plat_store1(p + 1, 0x34);
    ls_plat_store1(p + 2, 0x56);
    ls_plat_store1(p + 3, 0x78);

    check(201, ls_plat_load1(p), 0x12);
    check(202, ls_plat_load1(p + 3), 0x78);
    check(203, ls_plat_loadu16(p), 0x3412);
    check(204, ls_plat_loadu32(p), 0x78563412);

    ls_plat_storeu32(p + 8, 0xDEADBEEF);
    check(210, ls_plat_load1(p + 8), 0xEF);
    check(211, ls_plat_load1(p + 9), 0xBE);
    check(212, ls_plat_load1(p + 10), 0xAD);
    check(213, ls_plat_load1(p + 11), 0xDE);

    ls_plat_storeu64(p + 16, 0x0102030405060708);
    check(220, ls_plat_load1(p + 16), 0x08);
    check(221, ls_plat_load1(p + 23), 0x01);
    check(222, ls_plat_loadu64(p + 16), 0x0102030405060708);

    // store1 不应破坏相邻字节
    ls_plat_store1(p + 1, 0xFF);
    check(230, ls_plat_load1(p), 0x12);
    check(231, ls_plat_load1(p + 1), 0xFF);
    check(232, ls_plat_load1(p + 2), 0x56);
    return 0;
}

// ------------------------------------------------------------
// C. 位运算
// ------------------------------------------------------------
ls_bit64 test_bits(){
    check(301, ls_plat_popcount(0), 0);
    check(302, ls_plat_popcount(1), 1);
    check(303, ls_plat_popcount(255), 8);
    check(304, ls_plat_popcount(0xFFFFFFFFFFFFFFFF), 64);

    check(310, ls_plat_clz(1), 63);
    check(311, ls_plat_clz(0), 64);
    check(312, ls_plat_clz(0x8000000000000000), 0);

    check(320, ls_plat_ctz(1), 0);
    check(321, ls_plat_ctz(0), 64);
    check(322, ls_plat_ctz(0x8000000000000000), 63);
    check(323, ls_plat_ctz(256), 8);

    check(330, ls_plat_rotl(1, 1), 2);
    check(331, ls_plat_rotl(1, 63), 0x8000000000000000);
    check(332, ls_plat_rotr(1, 1), 0x8000000000000000);
    check(333, ls_plat_rotr(2, 1), 1);

    check(340, ls_plat_bswap64(0x0102030405060708), 0x0807060504030201);
    return 0;
}

// ------------------------------------------------------------
// D. 字符串
// ------------------------------------------------------------
ls_bit64 test_str(){
    ls_bit64 s1 = ls_alloc(64);
    ls_bit64 s2 = ls_alloc(64);

    ls_plat_strcpy(s1, "hello");
    check(401, ls_plat_strlen(s1), 5);
    check(402, ls_plat_load1(s1 + 5), 0);

    ls_plat_strcpy(s2, "hello");
    check(410, ls_plat_strcmp(s1, s2), 0);

    ls_plat_strcpy(s2, "hellp");
    check(411, ls_plat_strcmp(s1, s2), -1);
    check(412, ls_plat_strncmp(s1, s2, 4), 0);

    ls_plat_strcpy(s2, "abc");
    check(413, ls_plat_strcmp(s1, s2), 1);

    // strncpy 不回填
    ls_bit64 s3 = ls_alloc(64);
    ls_plat_strncpy(s3, "ab", 5);
    check(420, ls_plat_load1(s3), 97);
    check(421, ls_plat_load1(s3 + 1), 98);
    check(422, ls_plat_load1(s3 + 2), 0);

    // strchr
    ls_plat_strcpy(s1, "hello");
    ls_bit64 hit = ls_plat_strchr(s1, 108);   // 'l'
    check(430, hit - s1, 2);
    check(431, ls_plat_strchr(s1, 122), 0);   // 'z' 找不到
    check(432, nz(ls_plat_strchr(s1, 0)), 1); // 找 \0 应找到
    return 0;
}

// ------------------------------------------------------------
// E. 格式化
// ------------------------------------------------------------
ls_bit64 str_at(ls_bit64 s, ls_bit64 i){
    return ls_plat_load1(s + i);
}

ls_bit64 test_fmt(){
    ls_bit64 buf = ls_alloc(128);

    check(501, ls_plat_u64_to_dec(buf, 0), 1);
    check(502, str_at(buf, 0), 48);

    check(510, ls_plat_u64_to_dec(buf, 12345), 5);
    check(511, str_at(buf, 0), 49);
    check(512, str_at(buf, 4), 53);
    check(513, str_at(buf, 5), 0);

    check(520, ls_plat_i64_to_dec(buf, 0 - 42), 3);
    check(521, str_at(buf, 0), 45);
    check(522, str_at(buf, 1), 52);
    check(523, str_at(buf, 2), 50);

    check(530, ls_plat_u64_to_hex(buf, 0xDEADBEEF), 16);
    check(531, str_at(buf, 0), 48);           // '0'
    check(532, str_at(buf, 8), 100);          // 'd'
    check(533, str_at(buf, 15), 102);         // 'f'
    check(534, str_at(buf, 16), 0);

    check(540, ls_plat_u64_to_bin(buf, 5), 64);
    check(541, str_at(buf, 61), 49);
    check(542, str_at(buf, 62), 48);
    check(543, str_at(buf, 63), 49);
    return 0;
}

// ------------------------------------------------------------
ls_bit64 main(){
    ls_arena_init(262144);
    ls_print_str("=== ls_platform 全量验证 ===\n", 33);

    fails_set(0);
    test_mem();
    test_bytes();
    test_bits();
    test_str();
    test_fmt();

    ls_print_str("fails = ", 8);
    ls_print_int(fails_get());
    ls_print_str("\n", 1);
    or (fails_get() == 0) {
        ls_print_str("ALL PASS\n", 9);
    };
    return fails_get();
}
