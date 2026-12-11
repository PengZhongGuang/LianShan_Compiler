// tests/runtime/test_mem.ls
// 目的：ls_memcpy / ls_memset 行为对照（C 版 runtime/mem.s vs 连山版 src/runtime_ls/mem.ls）
// 用法：bash tests/runtime/run_diff.sh
// 期望：两侧输出逐字节一致（退出码 0）
module main;

extern ls_bit64 ls_alloc(ls_bit64 n);
extern ls_bit64 ls_arena_init(ls_bit64 n);
extern ls_bit64 ls_memcpy(ls_bit64 dst, ls_bit64 src, ls_bit64 n);
extern ls_bit64 ls_memset(ls_bit64 dst, ls_bit64 c, ls_bit64 n);
extern ls_bit64 ls_print_int(ls_bit64 x);
extern ls_bit64 ls_print_ln();

ls_bit64 loadw(ls_bit64 addr){
    ls_bit64 *pp[] = addr;
    return pp[0];
}

ls_bit64 sum_n(ls_bit64 p, ls_bit64 n){
    ls_bit64 i = 0;
    ls_bit64 acc = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 w = loadw(p + i);
        acc = acc + (w & 255);
        i = i + 1;
    };
    return acc;
}

ls_bit64 main(){
    ls_arena_init(65536);
    ls_bit64 a = ls_alloc(4096);
    ls_bit64 b = ls_alloc(4096);

    // 1. memcpy 0 字节
    ls_memset(a, 0, 32);
    ls_print_int(sum_n(a, 32));
    ls_print_ln();

    // 2. memcpy 1 / 7 / 8 / 9 / 15 / 16 字节边界
    ls_memset(b, 200, 32);
    ls_memcpy(b, "ABCDEFGH", 8);
    ls_print_int(sum_n(b, 16));
    ls_print_ln();

    // 3. memcpy 非 8 倍数 + 返回值
    ls_bit64 r = ls_memcpy(a, b, 13);
    ls_print_int(r - a);
    ls_print_int(sum_n(a, 32));
    ls_print_ln();

    // 4. memset 各种值
    ls_memset(a, 0, 24);
    ls_print_int(sum_n(a, 24));
    ls_print_ln();
    ls_memset(a, 255, 24);
    ls_print_int(sum_n(a, 24));
    ls_print_ln();
    ls_memset(a, 1, 24);
    ls_print_int(sum_n(a, 24));
    ls_print_ln();

    // 5. 大块 4096 字节 memset + memcpy
    ls_memset(a, 3, 4096);
    ls_memcpy(b, a, 4096);
    ls_print_int(sum_n(b, 4096));
    ls_print_ln();

    // 6. memcpy 重叠区域（dst > src）—— 按字节语义
    ls_memset(a, 0, 64);
    ls_memcpy(a, "12345678", 8);
    ls_memcpy(a + 2, a, 6);
    ls_print_int(sum_n(a, 16));
    ls_print_ln();
    return 0;
}
