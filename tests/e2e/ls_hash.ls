// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/ls_hash.ls
// 连山底层库 —— 哈希体系（简化版）
//
// 对应 C 版：ls_libc_hash.h
//
// 简化版：
//   L1：简单 32 位哈希（h * 31 + b）
//   L2：FNV-1a 64（用简化 seed）
//   L3：占位（需要 LS_UInt128）

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module ls_hash;

extern ls_bit64 ls_char_at:(ls_bit8*)s,i:(ls_bit64)i;

/* L1：快速哈希（32 位） */
open ls_bit64 ls_hash_l1:(ls_bit8*)data,len:(ls_bit64)len{
    ls_bit64 h= 0;
    ls_bit64 i= 0;
    loop (; i < len ; ; ;) {
        ls_bit64 b = ls_char_at:data,i:i;
        h = h * 31 + b;
        h = h & 4294967295;   /* 截断到 32 位 */
        i = i + 1;
    };
    return h;
}

/* L2：通用哈希（FNV-1a 64，简化 seed） */
open ls_bit64 ls_hash_l2:(ls_bit8*)data,len:(ls_bit64)len{
    ls_bit64 h= 14695981039;   /* 简化 seed（原值太大） */
    ls_bit64 i= 0;
    loop (; i < len ; ; ;) {
        ls_bit64 b = ls_char_at:data,i:i;
        h = h ^ b;
        h = h * 1099511628211;
        i = i + 1;
    };
    return h;
}

/* L3：安全哈希（占位） */
open ls_bit64 ls_hash_l3:(ls_bit64)data,len:(ls_bit64)len,key:(ls_bit64)key{
    return 0;
}