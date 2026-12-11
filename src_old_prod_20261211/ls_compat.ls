// src/ls_compat.ls —— 生产版兼容层（桥接 BaseLibrary 缺失符号）
//
// 目的：生产版删除 src/runtime_ls、src/memory_ls、src/platform、src/platform_asm 后，
//       运行时全部改走 libls_baselib.lslib + libls_platform.lslib。
//       但基础库 arena 对外**没有 open** ar_alloc_p / ar_reset 这两个名字
//       （只有 ls_alloc=TRANSIENT清零 / ls_arena_reset=清 TRANSIENT / ls_ar_alloc_t），
//       PERSISTENT 层分配与 TRANSIENT 清理需要薄糖，这里补齐，语义等价。
//
// 用法：编译器 module-dir 同目录需一并放入基础库的 arena 各层 .ls
//       （arena/mem_ptr/mem_slot/mem_hdr/mem_chunk/mem_realloc），本文件 import 它们。
//       链接期仍走 libls_baselib.lslib + libls_platform.lslib。

module ls_compat;

import arena;

// PERSISTENT 层分配：等价 ar_alloc(MP_LAYER_P, n, MP_OWNED)
//   AST / SymTab / IR / Loader 等长寿数据必须落 PERSISTENT 层，
//   不能走 TRANSIENT（ls_alloc），否则出口清理会整层回收。
open ls_bit64 ls_alloc_p:(ls_bit64)n{
    const ls_bit64 MP_LAYER_P2 = 0;
    const ls_bit64 MP_OWNED2   = 0;
    return ar_alloc(MP_LAYER_P2, n, MP_OWNED2);
}

// 清空 TRANSIENT 层：等价 ar_reset(MP_LAYER_T)
open ls_bit64 ls_arena_reset_t(){
    const ls_bit64 MP_LAYER_T2 = 1;
    return ar_reset(MP_LAYER_T2);
}
