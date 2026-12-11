// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/ls_region.ls
// 连山底层库 —— Region（内存区域）
//
// 对应 C 版：ls_libc_region.h
//
// Region = 连续内存块 + 元数据（data / cap / used / next）

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module ls_region;

extern ls_mem *ls_alloc (ls_bit64 n);

open bitGroup LS_Region {
    ls_bit64 data;   /* 数据块地址 */
    ls_bit64 cap;   /* 总容量（字节） */
    ls_bit64 used;   /* 已用（字节） */
    ls_bit64 next;   /* 下一个 Region（链表） */
}

/* 创建 Region */
 open LS_Region *ls_region_create(ls_bit64 data,ls_bit64 cap){
    ls_mem *mem = ls_alloc(32);   /* 4 个 ls_bit64 */

    LS_Region *r = mem;   /* 4 个 ls_bit64 */
    r.data = data;
    r.cap = cap;
    r.used = 0;
    r.next = 0;
    return r;
}

/* 分配 n 字节（bump pointer） */
open ls_bit64 ls_region_alloc(LS_Region *r,ls_bit64 n)
// [v3.1 已废弃 EnterMust] 原消息：region cannot be NULL
{
    or (r == 0) { return 0; };
    or (r.used + n > r.cap) {
        return 0;   /* 失败 */
    } or (1) {
        ls_bit64 addr = r.data + r.used;
        r.used = r.used + n;
        return addr;
    };
}

/* 重置 */
open ls_bit64 ls_region_reset(LS_Region *r)
// [v3.1 已废弃 EnterMust] 原消息：region cannot be NULL
{
    or (r == 0) { return 0; };
    r.used = 0;
    return 0;
}

/* 剩余容量 */
open ls_bit64 ls_region_remaining(LS_Region *r)
// [v3.1 已废弃 EnterMust] 原消息：region cannot be NULL
{
    or (r == 0) { return 0; };
    return r.cap - r.used;
}