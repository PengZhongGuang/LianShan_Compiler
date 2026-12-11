// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/ls_spec.ls
// 连山底层库 —— 形式化验证嵌入（简化版）
//
// 对应 C 版：ls_libc_spec.h
//
// 简化版：
//   LS_ProofObligation：证明义务（条件文本 + 消息 + 状态 + 哈希）
//   ls_spec_obligation_new / mark_proved / mark_failed
//   ls_invariant_check：不变式检查

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module ls_spec;

extern ls_mem *ls_alloc (ls_bit64 n);

/* 证明状态 */
open const  ls_bit64 LS_PROOF_PENDING = 0;
open const  ls_bit64 LS_PROOF_PROVED = 1;
open const  ls_bit64 LS_PROOF_FAILED = 2;

/* 证明义务 */
open bitGroup LS_ProofObligation {
    ls_bit64 cond_text;   /* 条件文本地址（编译期生成） */
    ls_bit64 msg_text;   /* 消息文本地址 */
    ls_bit64 status;   /* 0=待证，1=已证，2=失败 */
    ls_bit64 hash;   /* 义务哈希（契约哈希） */
}

/* 创建证明义务 */
 open LS_ProofObligation *ls_spec_obligation_new(ls_bit64 cond,ls_bit64 msg,ls_bit64 hash){
    LS_ProofObligation *o = ls_alloc(32);
    o.cond_text = cond;
    o.msg_text = msg;
    o.status = LS_PROOF_PENDING;
    o.hash = hash;
    return o;
}

/* 标记已证 */
open ls_bit64 ls_spec_mark_proved(LS_ProofObligation *o)
// [v3.1 已废弃 EnterMust] 原消息：obligation cannot be NULL
{
    or (o == 0) { return 0; };
    o.status = LS_PROOF_PROVED;
    return 0;
}

/* 标记失败 */
open ls_bit64 ls_spec_mark_failed(LS_ProofObligation *o)
// [v3.1 已废弃 EnterMust] 原消息：obligation cannot be NULL
{
    or (o == 0) { return 0; };
    o.status = LS_PROOF_FAILED;
    return 0;
}

/* 查询状态 */
open ls_bit64 ls_spec_status(LS_ProofObligation *o)
// [v3.1 已废弃 EnterMust] 原消息：obligation cannot be NULL
{
    or (o == 0) { return 0; };
    return o.status;
}

/* 不变式检查：cond 为真返回 1，否则返回 0 */
open ls_bit64 ls_invariant_check:(ls_bit64)cond{
    or (cond != 0) {
        return 1;
    } or (1) {
        return 0;
    };
}