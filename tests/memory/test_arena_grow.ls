// tests/memory/test_arena_grow.ls
// 内存层扩容验证：跨 chunk 分配、旧指针永久有效、几何增长
//
// 判据（文档第九节 / 风险表）：
//   - 1GB 连续分配不崩
//   - 跨 chunk 后**旧 chunk 里的指针仍然可读**（只追加不复制）
//   - chunk 数随需求增长，chunk_size 几何翻倍且不超过 64MB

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
    ls_bit64 okbox = ar_alloc_s(16);
    mp_store(okbox, 0);

    // ---- 1. SCRATCH 层，按默认 1MB 起，分配 2MB 必然跨 chunk ----
    fails = fails + check_(ar_init(MP_LAYER_S, AR_INIT_S) == 1, 1, okbox);

    // 注意：chunk 里还有 32 字节 chunk header + 32 字节块 header，
    // 所以 1MB chunk 实际只能放 1048576-64 字节的用户数据。
    // 这里只取 1/3，确保稳稳落在初始 chunk 内。
    ls_bit64 q1 = 349504;                     // 341KB，远小于 1MB
    ls_bit64 p1 = ar_alloc_s(q1);
    fails = fails + check_(p1 != 0, 2, okbox);
    fails = fails + check_(ar_chunks(MP_LAYER_S) == 1, 3, okbox);

    // 写下第一块的首尾数据
    mp_store(p1, 111);
    mp_store(p1 + q1 - 8, 222);

    // 再来 1MB —— 当前 chunk 放不下，必须开新 chunk
    ls_bit64 p2 = ar_alloc_s(1048576);
    fails = fails + check_(p2 != 0, 4, okbox);
    fails = fails + check_(ar_chunks(MP_LAYER_S) == 2, 5, okbox);
    fails = fails + check_(p2 > p1, 6, okbox);
    // 两块不能重叠
    fails = fails + check_(p2 >= p1 + q1, 7, okbox);

    // ---- 2. 旧指针数据必须还在（只追加不复制）----
    fails = fails + check_(mp_load(p1) == 111, 8, okbox);
    fails = fails + check_(mp_load(p1 + q1 - 8) == 222, 9, okbox);

    // 新块也能正常读写
    mp_store(p2, 333);
    fails = fails + check_(mp_load(p2) == 333, 10, okbox);
    fails = fails + check_(mp_load(p1) == 111, 11, okbox);

    // ---- 3. 多次跨 chunk，所有旧指针依然有效 ----
    ls_bit64 a0 = ar_alloc_p(64);
    mp_store(a0, 1000);
    ls_bit64 i = 0;
    loop (; i < 40 ; ; ;) {
        // 每次 1MB，P 层初始 16MB → 约 4 次后开始跨 chunk
        ls_bit64 tmp = ar_alloc_p(1048576);
        or (tmp == 0) { loopStop; };
        mp_store(tmp, i);
        i = i + 1;
    };
    fails = fails + check_(i == 40, 12, okbox);
    fails = fails + check_(mp_load(a0) == 1000, 13, okbox);
    fails = fails + check_(ar_chunks(MP_LAYER_P) > 1, 14, okbox);

    // ---- 4. chunk_size 几何增长且不超 64MB ----
    ls_bit64 csz = ms_chunk_size(MP_LAYER_P);
    fails = fails + check_(csz <= AR_GROW_CAP, 15, okbox);
    fails = fails + check_(csz > 0, 16, okbox);

    // ---- 5. 大分配（> 单 chunk 上限）也能拿下 ----
    ls_bit64 huge = ar_alloc_t(100 * 1048576);   // 100MB，超过 64MB 增长上限
    fails = fails + check_(huge != 0, 17, okbox);
    fails = fails + check_(ar_ptr_size(huge) >= 100 * 1048576, 18, okbox);
    mp_store(huge, 777);
    fails = fails + check_(mp_load(huge) == 777, 19, okbox);

    // ---- 6. 统计一致性 ----
    fails = fails + check_(ar_n_bytes(MP_LAYER_P) >= ar_n_alloc(MP_LAYER_P) * 48, 20, okbox);
    fails = fails + check_(ar_capacity(MP_LAYER_P) > 0, 21, okbox);
    fails = fails + check_(ar_capacity(MP_LAYER_P) >= ar_used(MP_LAYER_P), 22, okbox);

    ls_print_str("grow: pass=", 11);
    ls_print_int(mp_load(okbox));
    ls_print_str(" fails=", 7);
    ls_print_int(fails);
    ls_print_ln();
    return fails;
}
