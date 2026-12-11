// src/runtime_ls/mem.ls
// 无名语言版 runtime：内存操作（S8.2 → S8.9 改为走平台层）
//
// 对应 C 版 runtime/mem.s 的 ls_memcpy / ls_memset，符号名与签名完全一致，
// 可直接替换 runtime/mem.o 参与链接。
//
//   符号名不能叫 ls_memcpy / ls_memset（main.ls 用 extern ls_mem *ls_alloc
//   风格声明，同名在 sema 里会报「返回类型歧义」），所以用 rt_ 前缀。
//   合并由 scripts/ls_rt_alias.sh 生成跳板 _ls_memcpy -> _ls_rt_memcpy。
//
// 【本文件允许写的】
//   只写「算法」：循环、边界、返回值。直接用 *p[] 按 8 字节字读写。
//
// 【本文件禁止写的】
//   底层指令级操作（按字节拆字、字节掩码、字节序翻转、按字节访问外部地址）
//   一律调用平台层：
//       ls_plat_get_byte / ls_plat_put_byte   从字里取/放一个字节
//       ls_plat_load1    / ls_plat_store1     按字节访问任意地址
//   理由：无名语言没有内联汇编，这些操作换平台（aarch64）就要重写；
//        由 ls_function_generation 按探针结果生成，本文件保持平台无关。
//
// 语义：按字节搬运 / 填充（与 .s 版一致），返回 dst。
// 零 syscall。

module mem_ls;

import ls_platform;

// ------------------------------------------------------------
// rt_memcpy(dst, src, n) → dst
//   8 字节字循环 + 尾部逐字节
// ------------------------------------------------------------
ls_bit64 rt_memcpy(ls_bit64 dst, ls_bit64 src, ls_bit64 n){
    ls_bit64 words = n / 8;
    ls_bit64 i = 0;
    loop (; i < words ; ; ;) {
        ls_bit64 w = ls_plat_load64(src + i * 8);
        ls_plat_store64(dst + i * 8, w);
        i = i + 1;
    };

    ls_bit64 off = words * 8;
    loop (; off < n ; ; ;) {
        ls_bit64 b = ls_plat_load1(src + off);
        ls_plat_store1(dst + off, b);
        off = off + 1;
    };
    return dst;
}

// ------------------------------------------------------------
// rt_memset(dst, c, n) → dst
// ------------------------------------------------------------
ls_bit64 rt_memset(ls_bit64 dst, ls_bit64 val, ls_bit64 n){
    ls_bit64 c = val & 255;
    ls_bit64 word = ls_plat_put_byte(0, 0, c);
    word = ls_plat_put_byte(word, 1, c);
    word = ls_plat_put_byte(word, 2, c);
    word = ls_plat_put_byte(word, 3, c);
    word = ls_plat_put_byte(word, 4, c);
    word = ls_plat_put_byte(word, 5, c);
    word = ls_plat_put_byte(word, 6, c);
    word = ls_plat_put_byte(word, 7, c);

    ls_bit64 words = n / 8;
    ls_bit64 i = 0;
    loop (; i < words ; ; ;) {
        ls_plat_store64(dst + i * 8, word);
        i = i + 1;
    };

    ls_bit64 off = words * 8;
    loop (; off < n ; ; ;) {
        ls_plat_store1(dst + off, c);
        off = off + 1;
    };
    return dst;
}

// ------------------------------------------------------------
// rt_memcmp(a, b, n) → 0 / -1 / 1
// ------------------------------------------------------------
ls_bit64 rt_memcmp(ls_bit64 a, ls_bit64 b, ls_bit64 n){
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 ca = ls_plat_load1(a + i);
        ls_bit64 cb = ls_plat_load1(b + i);
        or (ca < cb) { return 0 - 1; };
        or (ca > cb) { return 1; };
        i = i + 1;
    };
    return 0;
}

// ------------------------------------------------------------
// rt_memmove(dst, src, n) → dst   支持重叠
// ------------------------------------------------------------
ls_bit64 rt_memmove(ls_bit64 dst, ls_bit64 src, ls_bit64 n){
    or (dst == src) { return dst; };
    or (n == 0) { return dst; };
    or (dst < src) { return rt_memcpy(dst, src, n); };
    or (dst > src + n) { return rt_memcpy(dst, src, n); };
    ls_bit64 i = n;
    loop (; i > 0 ; ; ;) {
        i = i - 1;
        ls_bit64 b = ls_plat_load1(src + i);
        ls_plat_store1(dst + i, b);
    };
    return dst;
}
