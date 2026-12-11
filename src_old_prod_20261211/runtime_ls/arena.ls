// src/runtime_ls/arena.ls
// 无名语言版 runtime：Arena 内存管理（S9 —— 影子接入内存层三层 Arena）
//
// ============================================================
// 【本文件职责】
// ============================================================
//   目标程序（编译器产物）的 ls_alloc / ls_realloc 落到哪块内存上。
//
// ============================================================
// 【影子接入（爸爸定的策略）】
// ============================================================
//   1. 对外**保留 ls_alloc / ls_realloc 原有名字与签名**，不改编译器调用点
//   2. 内部转到 src/memory_ls/ 的三层 Arena（TRANSIENT 层）
//   3. 「影子」= 内存层首次分配时**自己 mmap**，不再依赖 runtime/arena.s 的
//      ls_arena_init 前置初始化 → 行为对调用方完全透明
//   4. 兼容旧契约：新块**仍然清零**（C5 延迟零初始化是后续步骤，
//      本步只换后端、不改语义，保证 e2e 可逐字节对照）
//   5. 旧接口 ls_arena_cap / ls_arena_used / ls_arena_reset 全部转发到新层，
//      语义等价：cap = 所有 chunk 总容量，used = 已用（不含 chunk header）
//
// ============================================================
// 【本文件不做】
// ============================================================
//   ❌ 不做 free —— 文档明确「无 free 概念」
//   ❌ 不改 ls_alloc 的「清零」语义（本步只做等价替换）
//   ❌ 不做 PERSISTENT / SCRATCH 的编译器分区（后续步骤）
//
// ============================================================
// 【与旧 .s 版的已知差异（唯一一条，有意）】
// ============================================================
//   旧 .s：容量固定（ls_arena_init 给的 size），超了返回 0
//   新 .ls：容量按 chunk 几何增长自动扩到 64MB × n
//   → 区别只在「分配失败」的触发点上，成功路径逐字节一致
//
// 符号：模块内叫 rt_xxx，由 make 的 sed 重命名为 ls_rt_xxx，
//       再由 scripts/ls_rt_alias.sh 生成 _ls_xxx 跳板。
//       memory_ls 的符号不带 rt_ 前缀，sed 不会误改。

module arena_ls;

// ---- 内存层（src/memory_ls/）----
import mem_ptr;
import mem_slot;
import mem_hdr;
import mem_chunk;
import arena_core;     // 内存层三层 Arena（= memory_ls/arena.ls，Makefile 里改 module 名隔离）
import mem_realloc;    // 原子 realloc
import ls_platform;    // mmap 原语（ls_plat_mmap）

// ---- 无名语言版 runtime mem（链接时由 _rt_memcpy 重命名而来）----
extern ls_bit64 ls_memcpy(ls_bit64 dst, ls_bit64 src, ls_bit64 n);

// ------------------------------------------------------------
// 兼容旧契约：ls_arena_init(size)
//
// 【为什么还留着】
//   runtime/arena.s 已删除（mmap 归平台层），但所有程序入口（main / 测试）
//   仍在调 ls_arena_init(n)。函数本身继续存在，只是语义从「固定容量 bump」
//   变成「预留 n 字节给 TRANSIENT 层」——超出后内存层自动扩 chunk。
//
//   返回值：1 成功 / 0 失败（旧 .s 版是 0 成功 / -1 失败，
//   但所有调用方都不看返回值，故统一成内存层约定）
// ------------------------------------------------------------
ls_bit64 rt_ar_init(ls_bit64 size){
    // 无名语言参数不可赋值 → 先落到局部变量
    ls_bit64 sz = size;
    or (sz < AR_INIT_T) { sz = AR_INIT_T; };
    return ar_init(MP_LAYER_T, sz);
}

// ------------------------------------------------------------
// PERSISTENT 层初始大小（编译器专用）
//   文档 AR_INIT_P = 16MB 是给普通程序的估值；
//   编译器要编译 main.ls（1.1 万行），AST/SymTab/IR 实测远超 16MB。
//   给 64MB 起步，不够时内存层仍会按 chunk 几何增长自动扩。
// ------------------------------------------------------------
const ls_bit64 AR_COMPILER_P = 67108864;

// ------------------------------------------------------------
// 内部：确保 TRANSIENT 层已初始化
//   影子接入的核心 —— 调用方没调 ls_arena_init 也能工作
// ------------------------------------------------------------
ls_bit64 rt_ar_ensure(){
    or (ms_first(MP_LAYER_T) != 0) { return 1; };
    /* v2.0：层初始化失败 → abort（ar_alloc 已不再返回 0，这里同步） */
    or (ar_init(MP_LAYER_T, AR_INIT_T) == 0) { ls_plat_abort(); return 0; };
    return 1;
}

// ------------------------------------------------------------
// rt_alloc(n) → 指针（失败返回 0）
//   对齐 + 不清零（由调用方决定）→ 这里补清零保持旧语义
// ------------------------------------------------------------
ls_bit64 rt_ar_alloc(ls_bit64 n){
    or (rt_ar_ensure() == 0) { return 0; };

    ls_bit64 p = ar_alloc(MP_LAYER_T, n, MP_OWNED);
    or (p == 0) { return 0; };

    // 旧 .s 版语义：分配即清零（与本层 C5「延迟零初始化」不同，
    // 本步为等价替换刻意保留；改语义时删掉这一段即可）
    // 只用 mem_ptr 的 mp_store，不依赖 string 模块，避免循环依赖
    ls_bit64 words = n / 8;
    ls_bit64 i = 0;
    loop (; i < words ; ; ;) {
        mp_store(p + i * 8, 0);
        i = i + 1;
    };
    ls_bit64 off = words * 8;
    ls_bit64 j = 0;
    loop (; j < n - off ; ; ;) {
        mp_store(p + off + j, 0);
        j = j + 1;
    };
    return p;
}

// ------------------------------------------------------------
// rt_ar_reset() → 清空 TRANSIENT 层（chunk 全部归还 mmap）
// ------------------------------------------------------------
ls_bit64 rt_ar_reset(){
    or (ms_first(MP_LAYER_T) == 0) { return 1; };
    return ar_reset(MP_LAYER_T);
}

// ------------------------------------------------------------
// rt_ar_cap() → 总容量（所有 chunk 之和）
// ------------------------------------------------------------
ls_bit64 rt_ar_cap(){
    or (ms_first(MP_LAYER_T) == 0) { return 0; };
    return ar_capacity(MP_LAYER_T);
}

// ------------------------------------------------------------
// rt_ar_used() → 已用字节（不含 chunk header，与内存层统计一致）
// ------------------------------------------------------------
ls_bit64 rt_ar_used(){
    or (ms_first(MP_LAYER_T) == 0) { return 0; };
    return ar_used(MP_LAYER_T);
}

// ------------------------------------------------------------
// rt_realloc(old, n) → 新指针（失败 0）
//   原子：失败不动旧块（旧 .s 版也是先分配后复制，天然原子）
//   超出容量时内存层自动扩 chunk，不需要手工搬
// ------------------------------------------------------------
ls_bit64 rt_ar_realloc(ls_bit64 oldp, ls_bit64 n){
    or (rt_ar_ensure() == 0) { return 0; };
    return mr_realloc(MP_LAYER_T, oldp, n);
}

// ------------------------------------------------------------
// rt_ar_alloc_persist(n) → PERSISTENT 层分配（清零，同 ls_alloc 语义）
//   P2 逐层切换用：AST / SymTab / IR / Loader 这些跨整个编译过程
//   都活着的对象走这层，生命周期到进程退出，TRANSIENT 的 reset 影响不到它
// ------------------------------------------------------------
ls_bit64 rt_ar_alloc_persist(ls_bit64 n){
    // 编译器要编译 main.ls 这种 1.1 万行源码，AST/SymTab/IR 实测远超 16MB
    // （文档 AR_INIT_P=16MB 是给普通程序的估值），这里按编译器实际需要给 64MB
    // ⚠️ 已初始化 → 直接进分配，不能 return（这里曾误写 return 1，
    //    导致第二次调用返回「指针 1」→ 段错误 0x1）
    or (ms_first(MP_LAYER_P) == 0) {
        or (ar_init(MP_LAYER_P, AR_COMPILER_P) == 0) { return 0; };
    };
    or (ar_init(MP_LAYER_P, AR_COMPILER_P) == 0) { return 0; };
    ls_bit64 p = ar_alloc(MP_LAYER_P, n, MP_OWNED);
    or (p == 0) { return 0; };
    ls_bit64 words = n / 8;
    ls_bit64 i = 0;
    loop (; i < words ; ; ;) {
        mp_store(p + i * 8, 0);
        i = i + 1;
    };
    ls_bit64 off = words * 8;
    ls_bit64 j = 0;
    loop (; j < n - off ; ; ;) {
        mp_store(p + off + j, 0);
        j = j + 1;
    };
    return p;
}

// ------------------------------------------------------------
// rt_ar_used_persist() / rt_ar_used_transient() → 分层统计
//   P2 验收用：能分别看出「长生命周期」和「临时」各吃多少
// ------------------------------------------------------------
ls_bit64 rt_ar_used_persist(){
    or (ms_first(MP_LAYER_P) == 0) { return 0; };
    return ar_used(MP_LAYER_P);
}

ls_bit64 rt_ar_used_transient(){
    or (ms_first(MP_LAYER_T) == 0) { return 0; };
    return ar_used(MP_LAYER_T);
}

// ------------------------------------------------------------
// rt_ar_reset_transient() → 只清 TRANSIENT，不动 PERSISTENT
// ------------------------------------------------------------
ls_bit64 rt_ar_reset_transient(){
    or (ms_first(MP_LAYER_T) == 0) { return 1; };
    return ar_reset(MP_LAYER_T);
}

// ------------------------------------------------------------
// rt_ar_alloc_t(n) → TRANSIENT 层临时缓冲（v2.0）
//
//   编译器内部临时缓冲专用（用户代码禁止使用）。
//   与 rt_ar_alloc 的区别：v2.0 起 ar_alloc 失败直接 abort，
//   所以这里不再有 0 返回的分支；保留 ensure 只为「首次自动初始化」。
//   make 的 sed 会把 rt_ar_alloc_t → ls_rt_ar_alloc_t，
//   对外跳板名 ls_ar_alloc_t 由 ls_rt_alias.sh 的 ALIAS 生成。
// ------------------------------------------------------------
ls_bit64 rt_ar_alloc_t(ls_bit64 n){
    or (rt_ar_ensure() == 0) { ls_plat_abort(); return 0; };
    return ar_alloc_t(n);
}
