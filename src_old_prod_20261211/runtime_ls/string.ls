// src/runtime_ls/string.ls
// 无名语言版 runtime：字符串操作（S8.1 + S8.3 → S8.9 改为走平台层）
//
// 对应 C 版 runtime/string.s，语义逐个对齐：
//   strlen(s)            → 长度（不含 \0）
//   strcmp(a, b)         → 0 / 负 / 正（首个不同字节之差）
//   strncmp(a, b, n)     → 同上，最多比 n 字节
//   char_at(s, i)        → s[i]（零扩展为 8 字节，不判越界）
//   strcpy(dst, src)     → 返回 dst，复制含 \0
//   strncpy(dst, src, n) → 返回 dst，遇 \0 即停（与 .s 版一致，不补 0）
//
// 【本文件允许写的】
//   只写「算法」：循环、边界、返回值。
//
// 【本文件禁止写的】
//   按字节读 / 写一律调用平台层：
//       ls_plat_load1(p) / ls_plat_store1(p, v)
//   理由同 mem.ls：无名语言没有内联汇编，字节访问换平台就要重写，
//        由 ls_function_generation 生成，本文件保持平台无关。
//
// 限制：
//   - 不判越界（与 .s 版一致）
//   - ls_emit_print_str 依赖 ls_print_str（syscall），保留在 .s 里
//
// 依赖：ls_strcat 需要 arena（ls_alloc），调用方须已 ls_arena_init。
//
// 符号：模块内叫 rt_xxx，由 make 重命名 _rt_xxx → _ls_xxx 参与链接。

module string_ls;

import ls_platform;

// ------------------------------------------------------------
// rt_char_at(s, i) → 第 i 字节（零扩展）
// ------------------------------------------------------------
ls_bit64 rt_char_at(ls_bit64 s, ls_bit64 i){
    return ls_plat_load1(s + i);
}

// ------------------------------------------------------------
// rt_strlen(s)
// ------------------------------------------------------------
ls_bit64 rt_strlen(ls_bit64 s){
    ls_bit64 i = 0;
    loop (; ; ; ;) {
        ls_bit64 c = ls_plat_load1(s + i);
        or (c == 0) { return i; };
        i = i + 1;
    };
    return i;
}

// ------------------------------------------------------------
// rt_strcmp(a, b) → 首个不同字节之差；相等返回 0
// ------------------------------------------------------------
ls_bit64 rt_strcmp(ls_bit64 a, ls_bit64 b){
    ls_bit64 i = 0;
    loop (; ; ; ;) {
        ls_bit64 ca = ls_plat_load1(a + i);
        ls_bit64 cb = ls_plat_load1(b + i);
        or (ca != cb) { return ca - cb; };
        or (ca == 0) { return 0; };
        i = i + 1;
    };
    return 0;
}

// ------------------------------------------------------------
// rt_strncmp(a, b, n) → 最多比 n 字节
// ------------------------------------------------------------
ls_bit64 rt_strncmp(ls_bit64 a, ls_bit64 b, ls_bit64 n){
    or (n == 0) { return 0; };
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 ca = ls_plat_load1(a + i);
        ls_bit64 cb = ls_plat_load1(b + i);
        or (ca != cb) { return ca - cb; };
        or (ca == 0) { return 0; };
        i = i + 1;
    };
    return 0;
}

// ------------------------------------------------------------
// rt_strcpy(dst, src) → dst（复制含 \0）
// ------------------------------------------------------------
ls_bit64 rt_strcpy(ls_bit64 dst, ls_bit64 src){
    ls_bit64 i = 0;
    loop (; ; ; ;) {
        ls_bit64 c = ls_plat_load1(src + i);
        ls_plat_store1(dst + i, c);
        or (c == 0) { return dst; };
        i = i + 1;
    };
    return dst;
}

// ------------------------------------------------------------
// rt_strncpy(dst, src, n) → dst
//   与 .s 版一致：遇 \0 立即停（不补 0），返回 dst
// ------------------------------------------------------------
ls_bit64 rt_strncpy(ls_bit64 dst, ls_bit64 src, ls_bit64 n){
    or (n == 0) { return dst; };
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 c = ls_plat_load1(src + i);
        ls_plat_store1(dst + i, c);
        or (c == 0) { return dst; };
        i = i + 1;
    };
    return dst;
}

// ------------------------------------------------------------
// rt_strcat(a, b) → 新字符串（arena 分配）
//   与 .s 版一致：返回 a+b 的拼接，含 \0；分配失败返回 0
// ------------------------------------------------------------
extern ls_bit64 ls_alloc(ls_bit64 n);

ls_bit64 rt_strcat(ls_bit64 a, ls_bit64 b){
    ls_bit64 la = rt_strlen(a);
    ls_bit64 lb = rt_strlen(b);
    ls_bit64 p = ls_alloc(la + lb + 1);
    or (p == 0) { return 0; };
    rt_strcpy(p, a);
    rt_strcpy(p + la, b);
    return p;
}
