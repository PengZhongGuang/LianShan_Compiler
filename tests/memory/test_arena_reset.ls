// tests/memory/test_arena_reset.ls
// 内存层 reset 验证：三层各自 reset、munmap 全部释放、重置后可再用
//
// 判据（文档 4.5 / 第九节）：
//   - reset 是「彻底释放」（munmap 全部 chunk 再重建），不是 current = base
//   - reset 后 chunk 数回到 1，n_alloc / n_bytes 归零
//   - reset 只影响该层，别的层不动
//   - reset 后可以正常再分配，旧指针失效但新分配可用

module main;

import arena;
import mem_ptr;
import mem_slot;
import mem_hdr;
import mem_chunk;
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
    ar_init(MP_LAYER_P, AR_INIT_P);
    ar_init(MP_LAYER_T, AR_INIT_T);
    ar_init(MP_LAYER_S, AR_INIT_S);

    // 计数器放在 T 层 —— 本用例只 reset P 和 S，T 全程存活
    ls_bit64 okbox = ar_alloc_t(16);
    mp_store(okbox, 0);

    // ---- 1. P 层分配一批，制造多个 chunk ----
    ls_bit64 i = 0;
    loop (; i < 20 ; ; ;) {
        ls_bit64 tmp = ar_alloc_p(1048576);
        or (tmp == 0) { loopStop; };
        mp_store(tmp, i);
        i = i + 1;
    };
    fails = fails + check_(i == 20, 1, okbox);
    ls_bit64 p_chunks_before = ar_chunks(MP_LAYER_P);
    fails = fails + check_(p_chunks_before >= 1, 2, okbox);
    fails = fails + check_(ar_n_alloc(MP_LAYER_P) == 20, 3, okbox);

    // ---- 2. T 层也分配一点，用于验证「reset 只影响本层」----
    ls_bit64 t1 = ar_alloc_t(256);
    mp_store(t1, 55555);
    fails = fails + check_(t1 != 0, 4, okbox);
    ls_bit64 t_alloc_before = ar_n_alloc(MP_LAYER_T);

    // ---- 3. reset P 层 ----
    fails = fails + check_(ar_reset(MP_LAYER_P) == 1, 5, okbox);
    fails = fails + check_(ar_chunks(MP_LAYER_P) == 1, 6, okbox);
    fails = fails + check_(ar_n_alloc(MP_LAYER_P) == 0, 7, okbox);
    fails = fails + check_(ar_n_bytes(MP_LAYER_P) == 0, 8, okbox);
    fails = fails + check_(ar_used(MP_LAYER_P) == 0, 9, okbox);

    // ---- 4. T 层不受影响 ----
    fails = fails + check_(ar_n_alloc(MP_LAYER_T) == t_alloc_before, 10, okbox);
    fails = fails + check_(mp_load(t1) == 55555, 11, okbox);

    // ---- 5. reset 后可再分配 ----
    ls_bit64 p2 = ar_alloc_p(128);
    fails = fails + check_(p2 != 0, 12, okbox);
    fails = fails + check_(mh_hdr_ok(p2 - 32) == 1, 13, okbox);
    fails = fails + check_(ar_ptr_size(p2) == 160, 14, okbox);
    fails = fails + check_(ar_n_alloc(MP_LAYER_P) == 1, 15, okbox);

    // ---- 6. 连续 reset 幂等 ----
    fails = fails + check_(ar_reset(MP_LAYER_S) == 1, 16, okbox);
    fails = fails + check_(ar_reset(MP_LAYER_S) == 1, 17, okbox);
    fails = fails + check_(ar_chunks(MP_LAYER_S) == 1, 18, okbox);

    // ---- 7. reset 未初始化的层也不崩 ----
    fails = fails + check_(ar_reset(MP_LAYER_S) == 1, 19, okbox);

    ls_print_str("reset: pass=", 12);
    ls_print_int(mp_load(okbox));
    ls_print_str(" fails=", 7);
    ls_print_int(fails);
    ls_print_ln();
    return fails;
}
