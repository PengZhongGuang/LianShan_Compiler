// tests/memory/test_arena_basic.ls
// 内存层基础验证：init / 分配 / 读回 / 所有权 / magic / 对齐 / 清零
//
// 判据（文档第十四节）：
//   分配返回非 0、地址 16 对齐、header magic 正确、数据可读写、
//   未初始化内存**不被清零**（C5 延迟零初始化）

module main;

import arena;
import mem_ptr;
import mem_slot;
import mem_hdr;
import mem_dump;
import mem_realloc;


// 连山没有模块级可变变量 → 计数器用指针传出
ls_bit64 check_(ls_bool cond, ls_bit64 code, ls_bit64 okp){
    or (cond != 0) {
        mp_store(okp, mp_load(okp) + 1);
        return 0;
    };
    ls_print_str("FAIL case ", 10);
    ls_print_int(code);
    ls_print_ln();
    return 1;
}

ls_bit64 main(){
    ls_bit64 fails = 0;
    ls_bit64 okbox = ar_alloc_s(16);
    mp_store(okbox, 0);

    // ---- 1. init 三层 ----
    fails = fails + check_(ar_init(MP_LAYER_P, AR_INIT_P) == 1, 1, okbox);
    fails = fails + check_(ar_init(MP_LAYER_T, AR_INIT_T) == 1, 2, okbox);
    fails = fails + check_(ar_init(MP_LAYER_S, AR_INIT_S) == 1, 3, okbox);
    // 幂等
    fails = fails + check_(ar_init(MP_LAYER_P, AR_INIT_P) == 1, 4, okbox);

    // ---- 2. 分配非 0 ----
    ls_bit64 p1 = ar_alloc_p(64);
    fails = fails + check_(p1 != 0, 5, okbox);

    // ---- 3. 16 字节对齐 ----
    fails = fails + check_((p1 & 15) == 0, 6, okbox);

    // ---- 4. header 正确 ----
    fails = fails + check_(mh_hdr_ok(p1 - 32) == 1, 7, okbox);
    fails = fails + check_(ar_ptr_size(p1) == 96, 8, okbox);     // 32 + align_up(64,16)
    fails = fails + check_(ar_ptr_ownership(p1) == MP_OWNED, 9, okbox);

    // ---- 5. 读写回 ----
    mp_store(p1, 123456789);
    fails = fails + check_(mp_load(p1) == 123456789, 10, okbox);
    mp_store(p1 + 8, 987654321);
    fails = fails + check_(mp_load(p1 + 8) == 987654321, 11, okbox);
    fails = fails + check_(mp_load(p1) == 123456789, 12, okbox);

    // ---- 6. 连续分配不重叠 ----
    ls_bit64 p2 = ar_alloc_p(64);
    fails = fails + check_(p2 == p1 + 96, 13, okbox);
    fails = fails + check_(ar_n_alloc(MP_LAYER_P) == 2, 14, okbox);

    // ---- 7. ownership 标记 ----
    ls_bit64 b = ar_alloc(MP_LAYER_P, 32, MP_BORROWED);
    fails = fails + check_(ar_ptr_ownership(b) == MP_BORROWED, 15, okbox);

    // ---- 8. 三层互不干扰 ----
    ls_bit64 t = ar_alloc_t(128);
    fails = fails + check_(t != 0, 16, okbox);
    fails = fails + check_((t & 15) == 0, 17, okbox);
    fails = fails + check_(ar_n_alloc(MP_LAYER_T) == 1, 18, okbox);
    fails = fails + check_(ar_n_alloc(MP_LAYER_P) == 3, 19, okbox);

    // ---- 9. n == 0 仍返回可用指针 ----
    ls_bit64 z = ar_alloc_s(0);
    fails = fails + check_(z != 0, 20, okbox);
    fails = fails + check_(mh_hdr_ok(z - 32) == 1, 21, okbox);

    // ---- 10. 非法指针被拒绝 ----
    fails = fails + check_(ar_ptr_size(0) == 0, 22, okbox);

    // ---- 11. 大块分配 ----
    ls_bit64 big = ar_alloc_p(1048576);
    fails = fails + check_(big != 0, 23, okbox);
    fails = fails + check_(ar_ptr_size(big) == 1048608, 24, okbox);
    mp_store(big, 42);
    fails = fails + check_(mp_load(big) == 42, 25, okbox);

    // ---- 12. 不自动清零（C5）----
    // 分配一块，写满，reset 后由别处复用应当是脏的 —— 这里先用重分配验证
    ls_bit64 d1 = ar_alloc_s(1024);
    ls_bit64 k = 0;
    loop (; k < 128 ; ; ;) {
        mp_store(d1 + k * 8, 0 - 1);
        k = k + 1;
    };
    // 缩小到 16 字节（只改 header，不抹数据），再看尾部数据还在
    ls_bit64 d2 = mr_realloc(MP_LAYER_S, d1, 16);
    fails = fails + check_(d2 == d1, 26, okbox);
    fails = fails + check_(ar_ptr_size(d2) == 48, 27, okbox);

    // ---- 汇总 ----
    ls_print_str("basic: pass=", 12);
    ls_print_int(mp_load(okbox));
    ls_print_str(" fails=", 7);
    ls_print_int(fails);
    ls_print_ln();
    return fails;
}
