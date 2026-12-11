// tests/memory/test_arena_realloc.ls
// 内存层 realloc 验证：原地扩 / 缩小 / 跨块复制 / **原子失败**
//
// 判据（文档 4.4 / 风险表）：
//   - 缩小只改 header，指针不变
//   - 最后一个块原地扩，指针不变，数据不变
//   - 非最后一个块：异地重建，数据复制过来，旧块标 CONSUMED
//   - 失败时**原状态一个字节都不变**，返回 0
//   - p == 0 等价 alloc

module main;

import arena;
import mem_ptr;
import mem_slot;
import mem_hdr;
import mem_realloc;
import mem_dump;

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

    ar_init(MP_LAYER_T, AR_INIT_T);

    // ---- 1. p == 0 等价 alloc ----
    ls_bit64 a = mr_realloc(MP_LAYER_T, 0, 64);
    fails = fails + check_(a != 0, 1, okbox);
    fails = fails + check_(ar_ptr_size(a) == 96, 2, okbox);

    // ---- 2. 写数据后缩小：指针不变，header 变小 ----
    mp_store(a, 11111);
    mp_store(a + 8, 22222);
    // 缩到 16 字节用户区：只剩 b[0..15]，故只校验 b 和 b+8（都在 16 内）
    ls_bit64 b = mr_realloc(MP_LAYER_T, a, 16);
    fails = fails + check_(b == a, 3, okbox);
    fails = fails + check_(ar_ptr_size(b) == 48, 4, okbox);
    fails = fails + check_(mp_load(b) == 11111, 5, okbox);
    fails = fails + check_(mp_load(b + 8) == 22222, 6, okbox);

    // ---- 3. 缩小（最后一块，current 回退）后再扩 → 原地扩，指针不变 ----
    ls_bit64 c = mr_realloc(MP_LAYER_T, b, 4096);
    fails = fails + check_(c == b, 7, okbox);
    fails = fails + check_(ar_ptr_size(c) == 4128, 8, okbox);
    fails = fails + check_(mp_load(c) == 11111, 9, okbox);
    fails = fails + check_(mp_load(c + 8) == 22222, 10, okbox);

    // ---- 4. 非最后一块：先分配一个块挡住，再把 c **扩大** ----
    // 注意必须扩大（> 4096 用户区），缩小会走路径 1，不会触发异地重建
    ls_bit64 blocker = ar_alloc_t(64);
    fails = fails + check_(blocker > c, 11, okbox);

    ls_bit64 d = mr_realloc(MP_LAYER_T, c, 8192);
    fails = fails + check_(d != 0, 12, okbox);
    fails = fails + check_(d != c, 13, okbox);              // 异地重建
    fails = fails + check_(ar_ptr_size(d) == 8224, 14, okbox);
    fails = fails + check_(mp_load(d) == 11111, 15, okbox);
    fails = fails + check_(mp_load(d + 8) == 22222, 16, okbox);
    // 旧块标 CONSUMED
    fails = fails + check_(ar_ptr_ownership(c) == MP_CONSUMED, 17, okbox);
    // 新块仍是 OWNED
    fails = fails + check_(ar_ptr_ownership(d) == MP_OWNED, 18, okbox);

    // ---- 5. 原子失败：用超大 new_n 触发 mmap 失败 ----
    ls_bit64 e = ar_alloc_t(128);
    mp_store(e, 33333);
    mp_store(e + 8, 44444);
    ls_bit64 e_size_before = ar_ptr_size(e);
    ls_bit64 e_own_before = ar_ptr_ownership(e);
    ls_bit64 n_alloc_before = ar_n_alloc(MP_LAYER_T);

    // 请求一个天文数字（2^60 字节，肯定 mmap 不到）
    ls_bit64 huge_n = 1152921504606846976;
    ls_bit64 f = mr_realloc(MP_LAYER_T, e, huge_n);

    fails = fails + check_(f == 0, 19, okbox);                          // 返回 0
    fails = fails + check_(ar_ptr_size(e) == e_size_before, 20, okbox);  // 大小没变
    fails = fails + check_(ar_ptr_ownership(e) == e_own_before, 21, okbox); // 所有权没变
    fails = fails + check_(mp_load(e) == 33333, 22, okbox);             // 数据没变
    fails = fails + check_(mp_load(e + 8) == 44444, 23, okbox);         // 数据没变
    fails = fails + check_(ar_n_alloc(MP_LAYER_T) == n_alloc_before, 24, okbox); // 分配计数没变

    // ---- 6. 非法指针：拒绝且不动状态 ----
    ls_bit64 bad = mr_realloc(MP_LAYER_T, 12345, 64);
    fails = fails + check_(bad == 0, 25, okbox);

    // ---- 7. p == 0 且 new_n == 0 ----
    ls_bit64 g = mr_realloc(MP_LAYER_T, 0, 0);
    fails = fails + check_(g != 0, 26, okbox);

    ls_print_str("realloc: pass=", 14);
    ls_print_int(mp_load(okbox));
    ls_print_str(" fails=", 7);
    ls_print_int(fails);
    ls_print_ln();
    return fails;
}
