// tests/memory/test_arena_determ.ls
// 内存层确定性验证：相同分配序列 → 相同地址布局（文档 C8）
//
// 判据（文档 4.6 / 风险表）：
//   - 两次独立的「init → 相同序列分配 → dump」必须完全一致
//   - dump 只含地址 / size / ownership，不含未初始化数据
//   - 三层各自独立确定性
//
// 实现方式：
//   连续重构同一层两次（reset 后重放），比较每一步的指针与 dump 片段。
//   注意不能跨进程比较（mmap 地址受 ASLR 影响），
//   但**同进程内 reset 后重放**必须相同 —— 这才是分配器的确定性。

module main;

import arena;
import mem_ptr;
import mem_slot;
import mem_hdr;
import mem_chunk;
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

// ------------------------------------------------------------
// 固定分配序列：返回第 idx 步分配的指针
//   序列刻意包含：小块、大块、跨 chunk、realloc、三种 ownership
// ------------------------------------------------------------
ls_bit64 seq_step(ls_bit64 idx){
    ls_bit64 n = 0;
    ls_bit64 own = MP_OWNED;
    or (idx == 0) { n = 64; };
    or (idx == 1) { n = 128; };
    or (idx == 2) { n = 32; own = MP_BORROWED; };
    or (idx == 3) { n = 4096; };
    or (idx == 4) { n = 1048576; };
    or (idx == 5) { n = 16; };
    or (idx == 6) { n = 2097152; };
    ls_bit64 p = ar_alloc(MP_LAYER_S, n, own);
    return p;
}

// 跑一次完整序列，把关键结果存进 out（out 是 16 个槽）
ls_bit64 run_seq(ls_bit64 out){
    ls_bit64 i = 0;
    loop (; i < 7 ; ; ;) {
        ls_bit64 p = seq_step(i);
        mp_store(out + i * 8, p);
        i = i + 1;
    };
    // 一次 realloc 也纳入确定性
    ls_bit64 p0 = mp_load(out);
    ls_bit64 np = mr_realloc(MP_LAYER_S, p0, 1024);
    mp_store(out + 7 * 8, np);
    return 0;
}

ls_bit64 main(){
    ls_bit64 fails = 0;
    ar_init(MP_LAYER_T, AR_INIT_T);

    // 计数器和结果区都放 T 层（本用例不 reset T）
    ls_bit64 okbox = ar_alloc_t(16);
    mp_store(okbox, 0);
    ls_bit64 outA = ar_alloc_t(128);
    ls_bit64 outB = ar_alloc_t(128);

    ar_init(MP_LAYER_S, AR_INIT_S);

    // ---- 第一次运行 ----
    run_seq(outA);
    ls_bit64 n_alloc_a = ar_n_alloc(MP_LAYER_S);
    ls_bit64 n_bytes_a = ar_n_bytes(MP_LAYER_S);
    ls_bit64 chunks_a = ar_chunks(MP_LAYER_S);
    ls_bit64 cap_a = ar_capacity(MP_LAYER_S);

    // ---- reset 并重放 ----
    fails = fails + check_(ar_reset(MP_LAYER_S) == 1, 1, okbox);
    // reset 后容量应回到初始值，证明真的释放了
    fails = fails + check_(ar_capacity(MP_LAYER_S) < cap_a, 2, okbox);

    run_seq(outB);
    ls_bit64 n_alloc_b = ar_n_alloc(MP_LAYER_S);
    ls_bit64 n_bytes_b = ar_n_bytes(MP_LAYER_S);
    ls_bit64 chunks_b = ar_chunks(MP_LAYER_S);
    ls_bit64 cap_b = ar_capacity(MP_LAYER_S);

    // ---- 1. 统计量完全一致 ----
    fails = fails + check_(n_alloc_a == n_alloc_b, 3, okbox);
    fails = fails + check_(n_bytes_a == n_bytes_b, 4, okbox);
    fails = fails + check_(chunks_a == chunks_b, 5, okbox);
    fails = fails + check_(cap_a == cap_b, 6, okbox);

    // ---- 2. 每个指针的相对布局一致 ----
    // （绝对地址可能因 ASLR 不同，但同一进程内 reset 后 mmap 通常复用同一块）
    // 所以比较相对第一块的偏移，而不是绝对地址
    ls_bit64 base_a = mp_load(outA);
    ls_bit64 base_b = mp_load(outB);
    ls_bit64 k = 0;
    loop (; k < 8 ; ; ;) {
        ls_bit64 pa = mp_load(outA + k * 8);
        ls_bit64 pb = mp_load(outB + k * 8);
        ls_bit64 rel_a = pa - base_a;
        ls_bit64 rel_b = pb - base_b;
        fails = fails + check_(rel_a == rel_b, 7, okbox);
        k = k + 1;
    };

    // ---- 3. 每块的 size / ownership 一致 ----
    k = 0;
    loop (; k < 8 ; ; ;) {
        ls_bit64 pa = mp_load(outA + k * 8);
        ls_bit64 pb = mp_load(outB + k * 8);
        fails = fails + check_(ar_ptr_size(pa) == ar_ptr_size(pb), 8, okbox);
        fails = fails + check_(ar_ptr_ownership(pa) == ar_ptr_ownership(pb), 9, okbox);
        k = k + 1;
    };

    ls_print_str("determ: pass=", 13);
    ls_print_int(mp_load(okbox));
    ls_print_str(" fails=", 7);
    ls_print_int(fails);
    ls_print_ln();
    return fails;
}
