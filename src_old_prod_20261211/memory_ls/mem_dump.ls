// src/memory_ls/mem_dump.ls
// 无名语言内存层 —— Arena 状态转储（确定性验证的唯一手段）
//
// ============================================================
// 【用途】
// ============================================================
//   把某一层的 chunk 链表 + 每块 header 打印成固定格式文本。
//   两次相同分配序列 → dump 必须**逐字节一致**（文档 C8 / 风险表）。
//
// ============================================================
// 【为什么只打地址 / size / ownership，不打数据内容】
// ============================================================
//   地址由分配序列唯一决定，可控。
//   数据内容未初始化（文档 C5 延迟零初始化），打出来不确定，
//   会让 dump 失去可比性。所以只描述骨架，不描述肉。
//
// ============================================================
// 【为什么不复用 ls_nprint_hex】
// ============================================================
//   ls_nprint_hex 走 rt_p_scratch() → 依赖 arena 的 scratch buffer，
//   会造成 dump → print → arena 循环依赖。
//   dump 是调试工具，必须能在 arena 半初始化 / 已损坏时也能跑，
//   故自备一个不申请内存的定宽十六进制输出。
//
// ============================================================
// 【输出格式（定宽，可比）】
// ============================================================
//   arena layer=0 n_alloc=12 n_bytes=1024 chunks=1 type=0
//   chunk 0x0000000106000000 size=16777216
//     blk 0x0000000106000020 size=48 own=0
//
// ============================================================
// 【本文件不做】
// ============================================================
//   ❌ 不分配、不改状态（纯只读）
//
// 命名：md_*（memory dump）

module mem_dump;

import mem_ptr;
import mem_hdr;
import mem_slot;
import mem_chunk;

extern ls_bit64 ls_print_str(ls_bit64 s, ls_bit64 n);
extern ls_bit64 ls_print_int(ls_bit64 v);
extern ls_bit64 ls_print_ln();

// .s 侧提供的 8 字节静态字符缓冲（dump 专用，不占 arena）
extern ls_bit64 md_charbuf();

// ------------------------------------------------------------
// 单字符输出
// ------------------------------------------------------------
ls_bit64 md_putc(ls_bit64 ch){
    ls_bit64 s = md_charbuf();
    mp_store(s, ch);
    return ls_print_str(s, 1);
}

// ------------------------------------------------------------
// 定宽十六进制：0x + 16 位小写
//   逐 nibble 输出，不申请内存
// ------------------------------------------------------------
ls_bit64 md_hex(ls_bit64 v){
    ls_print_str("0x", 2);
    // ⚠️ i 必须是有符号：ls_bit64 无符号，i >= 0 恒真 → 死循环
    ls_bit64_symbol i = 60;
    loop (; i >= 0 ; ; ;) {
        ls_bit64 d = (v >> i) & 15;
        ls_bit64 ch = 0;
        or (d < 10) { ch = 48 + d; };
        or (d >= 10) { ch = 87 + d; };
        md_putc(ch);
        i = i - 4;
    };
    return 0;
}

// ------------------------------------------------------------
// md_dump(layer) → 0
// ------------------------------------------------------------
open ls_bit64 md_dump(ls_bit64 layer)
{
    or (layer >= 3) { return 0; };
    ls_print_str("arena layer=", 12);
    ls_print_int(layer);
    ls_print_str(" n_alloc=", 9);
    ls_print_int(ms_n_alloc(layer));
    ls_print_str(" n_bytes=", 9);
    ls_print_int(ms_n_bytes(layer));
    ls_print_str(" chunks=", 8);
    ls_print_int(mc_count(ms_first(layer)));
    ls_print_str(" type=", 6);
    ls_print_int(ms_type(layer));
    ls_print_ln();

    ls_bit64 ch = ms_first(layer);
    loop (; ; ; ;) {
        or (ch == 0) { loopStop; };

        ls_print_str("chunk ", 6);
        md_hex(ch);
        ls_print_str(" size=", 6);
        ls_print_int(mh_chunk_size(ch));
        ls_print_ln();

        // 遍历本 chunk 内的块
        ls_bit64 p = mh_chunk_data(ch);
        ls_bit64 lim = ch + mh_chunk_size(ch);
        loop (; ; ; ;) {
            or (p >= lim) { loopStop; };
            or (mh_hdr_ok(p) == 0) { loopStop; };
            ls_bit64 sz = mh_hdr_size(p);
            or (sz == 0) { loopStop; };
            ls_print_str("  blk ", 6);
            md_hex(p);
            ls_print_str(" size=", 6);
            ls_print_int(sz);
            ls_print_str(" own=", 5);
            ls_print_int(mh_hdr_own(p));
            ls_print_ln();
            p = p + sz;
        };

        ch = mh_chunk_next(ch);
    };
    return @(0 == 0);
}
