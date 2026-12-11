// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/ls_cap.ls
// 连山底层库 —— 能力令牌（LS_Cap）
//
// 对应 C 版：ls_libc_cap.h
//
// 简化版：6 字段（cap_id / version / magic / rights / state / target）。
// 未来可能扩展（parent / anchor_slot / ghost_entry 等）。

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module ls_cap;

extern ls_mem *ls_alloc (ls_bit64 n);

/* 权限位 */
 open const  ls_bit64 LS_RIGHT_READ = 1;
 open const  ls_bit64 LS_RIGHT_WRITE = 2;
 open const  ls_bit64 LS_RIGHT_EXEC = 4;

/* 状态 */
 open const  ls_bit64 LS_CAP_STATE_VALID = 0;
 open const  ls_bit64 LS_CAP_STATE_REVOKED = 1;
 open const  ls_bit64 LS_CAP_STATE_STALE = 2;

 open bitGroup LS_Cap {
    ls_bit64 cap_id;   /* 语义哈希 */
    ls_bit64 version;   /* 版本（失效检测） */
    ls_bit64 magic;   /* 不可伪造标记 */
    ls_bit64 rights;   /* 权限位掩码 */
    ls_bit64 state;   /* 状态 */
    ls_bit64 target;   /* 目标地址 */
}

/* 创建能力 */
 open LS_Cap *ls_cap_new(ls_bit64 cap_id, ls_bit64 rights, ls_bit64 target) {
    LS_Cap *c = ls_alloc(48);   /* 6 个 ls_bit64 */
    c.cap_id = cap_id;
    c.version = 1;
    c.magic = 83913853543455;     /* "LSCAP_" 的十进制近似 */
    c.rights = rights;
    c.state = LS_CAP_STATE_VALID;
    c.target = target;
    return c;
}

/* 验证能力是否有效 */
open ls_bit64 ls_cap_verify(LS_Cap *c)
// [v3.1 已废弃 EnterMust] 原消息：cap cannot be NULL
{
    or (c == 0) { return 0; };
    or (c.magic == 83913853543455) {
        or (c.state == LS_CAP_STATE_VALID) {
            return 1;
        } or (1) {
            return 0;
        };
    } or (1) {
        return 0;
    };
}

/* 撤销能力 */
open ls_bit64 ls_cap_revoke(LS_Cap *c)
// [v3.1 已废弃 EnterMust] 原消息：cap cannot be NULL
{
    or (c == 0) { return 0; };
    c.state = LS_CAP_STATE_REVOKED;
    return 0;
}