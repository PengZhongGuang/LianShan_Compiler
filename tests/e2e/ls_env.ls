// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/ls_env.ls
// 连山底层库 —— 环境上下文（LS_Env）
//
// 对应 C 版：ls_libc_env.h
//
// 设计：显式传递 env，零全局状态。

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module ls_env;

extern ls_mem *ls_alloc (ls_bit64 n);

open bitGroup LS_Env {
    /* 内存 */
    ls_bit64 arena;   /* ls_arena*（用 ls_bit64 模拟指针） */

    /* 标识 */
    ls_bit64 env_id;   /* 环境 ID（L2 哈希） */
    ls_bit64 generation;   /* 代际（密钥更新用） */

    /* 根信任 */
    ls_bit64 root_key_source;  /* 0=编译期, 1=TSC, 2=CPUID, 3=TSC+CPUID, 4=外部 */
    ls_bit64 root_key_hash;  /* 根密钥哈希（审计用） */
}

/* 创建环境 */
 open LS_Env *ls_env_create(ls_bit64 arena){
    LS_Env *e = ls_alloc(40);   /* 5 个 ls_bit64 */
    e.arena = arena;
    e.env_id = 0;
    e.generation = 1;
    e.root_key_source = 0;
    e.root_key_hash = 0;
    return e;
}

/* 判断环境是否有效 */
open ls_bit64 ls_env_is_valid(LS_Env *env)
// [v3.1 已废弃 EnterMust] 原消息：env cannot be NULL
{
    or (env == 0) { return 0; };
    or (env.env_id != 0) {
        return 1;
    } or (1) {
        return 0;
    };
}