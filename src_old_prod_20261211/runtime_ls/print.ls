// src/runtime_ls/print.ls
// 无名语言版 runtime：整数输出格式化（S8.6 → S8.9 全量走平台层）
//
// 对应 C 版 runtime/print.s，按「格式化 / 写出」两段拆分：
//
//   A. 纯格式化（写缓冲区，零 syscall）
//      rt_int_to_buf(buf, x)       → 字节数   十进制（负数带 '-'）
//      rt_uint_to_buf(buf, x)      → 字节数   无符号十进制
//      rt_hex_to_buf(buf, x)       → 字节数   "0x" + 小写十六进制
//      rt_u64_to_buf(buf, x)       → 字节数   无符号（内部用，尾部在 buf+64）
//
//   B. 适配层（格式化 + 写出，等价 .s 版 ls_print_*）
//      ls_nprint_int / ls_nprint_uint / ls_nprint_hex      → stdout
//      ls_nprint_strn / ls_nprint_ln                        → stdout
//      ls_nprint_int_to / ls_nprint_str_fd                 → 指定 fd
//
//   C. 保留在 .s（本文件不实现）
//      ls_print_fixed / ls_print_float —— 需要 x87/SSE 浮点，S8.10 再议
//
// 【本文件允许写的】
//   只写「算法」：进制拆位、符号、缓冲区布局。
//
// 【本文件禁止写的】
//   按字节读 / 写一律调用平台层：
//       ls_plat_load1 / ls_plat_store1 / ls_plat_u64_to_dec
//   write 走 ls_print_str / ls_print_str_fd（.s 保留部分，syscall 跳板）。
//
// 缓冲区布局（调用方须保证 ≥ 96 字节）：
//   buf[0..]        结果字符串，以 \0 结尾
//   buf[64..64+20]  十进制拆位临时区（从尾部向前填）
//
// 符号：模块内叫 rt_xxx，run_diff.sh 会 _rt_xxx → _ls_xxx 重命名；
//       适配层 ls_nprint_* 是**对外真实符号**，不重命名。

module print_ls;

import ls_platform;

// ------------------------------------------------------------
// 内部：写字符串末尾 \0（便于调试打印整串）
// ------------------------------------------------------------
ls_bit64 rt_p_terminate(ls_bit64 buf, ls_bit64 n){
    ls_plat_store1(buf + n, 0);
    return n;
}

// ------------------------------------------------------------
// rt_uint_to_buf(buf, x) → 字节数（无符号十进制）
//   拆位临时区：buf + 64，从尾部向前填，再正序拷回 buf
ls_bit64 rt_uint_to_buf(ls_bit64 buf, ls_bit64 x){
    ls_bit64 tmp = buf + 64;
    ls_bit64 n = 0;
    ls_bit64_uint v = x;
    or (v == 0) {
        ls_plat_store1(buf, 48);
        return rt_p_terminate(buf, 1);
    };
    // S8.10：v 声明为 ls_bit64_uint → '/' '%' 走无符号 div，'>' 走 seta
    loop (; v > 0 ; ; ;) {
        ls_bit64 d = v % 10;
        ls_plat_store1(tmp + (20 - n), 48 + d);
        n = n + 1;
        v = v / 10;
    };
    ls_bit64 start = 21 - n;
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 c = ls_plat_load1(tmp + start + i);
        ls_plat_store1(buf + i, c);
        i = i + 1;
    };
    return rt_p_terminate(buf, n);
}

// ------------------------------------------------------------
// rt_int_to_buf(buf, x) → 字节数（有符号十进制）
//   INT64_MIN 单独处理：0 - x 会溢出，改走无符号路径
// ------------------------------------------------------------
ls_bit64 rt_int_to_buf(ls_bit64 buf, ls_bit64 x){
    ls_bit64 v = x;
    or (v >= 0) { return rt_uint_to_buf(buf, v); };

    ls_bit64 n = 0;
    or (v == 0 - 9223372036854775807 - 1) {
        // -9223372036854775808：逐位拆绝对值 9223372036854775808
        n = rt_uint_to_buf(buf + 1, 9223372036854775807);
        ls_bit64 last = ls_plat_load1(buf + n);
        ls_plat_store1(buf + n, last + 1);
        ls_plat_store1(buf, 45);
        return rt_p_terminate(buf + 1, n) + 1;
    };
    ls_bit64 m = 0 - v;
    n = rt_uint_to_buf(buf + 1, m);
    ls_plat_store1(buf, 45);
    return n + 1;
}

// ------------------------------------------------------------
// 十六进制拆位完成后的收尾：tmp 里是逆序，正序拷到 buf+2，返回总长
ls_bit64 rt_hex_finish(ls_bit64 buf, ls_bit64 tmp, ls_bit64 n){
    // 跳过前导 0（buf[2] 起是逆序副本，最高位在前）
    ls_bit64 start = 0;
    loop (; start < n - 1 ; ; ;) {
        or (ls_plat_load1(tmp + (n - 1 - start)) != 48) {
            return rt_hex_copy(buf, tmp, n, start, 0);
        };
        start = start + 1;
    };
    return rt_hex_copy(buf, tmp, n, start, 0);
}

// 逆序临时区 → 正序写入 buf+2（从第 start 位开始），返回总长
ls_bit64 rt_hex_copy(ls_bit64 buf, ls_bit64 tmp, ls_bit64 n, ls_bit64 start, ls_bit64 j){
    ls_bit64 k = j;
    loop (; start + k < n ; ; ;) {
        ls_bit64 c = ls_plat_load1(tmp + (n - 1 - start - k));
        ls_plat_store1(buf + 2 + k, c);
        k = k + 1;
    };
    return rt_p_terminate(buf, 2 + k);
}

// rt_hex_to_buf(buf, x) → 字节数   "0x" + 小写十六进制（无前导 0）
// ------------------------------------------------------------
ls_bit64 rt_hex_to_buf(ls_bit64 buf, ls_bit64 x){
    ls_plat_store1(buf, 48);
    ls_plat_store1(buf + 1, 120);
    or (x == 0) {
        ls_plat_store1(buf + 2, 48);
        return rt_p_terminate(buf, 3);
    };
    ls_bit64 tmp = buf + 64;
    ls_bit64 n = 0;
    ls_bit64 v = x;
    // ⚠️ 循环条件用「未完成」标志，不要用 v > 0：
    //    无名语言 64 位有符号数，(负数 >> 4) 高位补 1 永远不会变 0，
    //    负数走 v > 0 会死循环；v == 0 也不行，负数右移永远不为 0。
    //    这里改为「最多拆 16 位十六进制」，n 到 16 即停，正负都正确。
    loop (; n < 16 ; ; ;) {
        ls_bit64 d = v & 15;
        ls_bit64 ch = 87 + d;
        or (d < 10) { ch = 48 + d; };
        ls_plat_store1(tmp + n, ch);
        n = n + 1;
        v = v >> 4;
    };
    return rt_hex_finish(buf, tmp, n);
}

// ============================================================
// 适配层：格式化 + 写出
//   依赖 .s 保留部分 ls_print_str / ls_print_str_fd（write）
//   与 .s 版 ls_alloc（arena）—— 所有调用方必须已 ls_arena_init
// ============================================================
extern ls_bit64 ls_alloc(ls_bit64 n);
extern ls_bit64 ls_print_str(ls_bit64 p, ls_bit64 n);
extern ls_bit64 ls_print_str_fd(ls_bit64 fd, ls_bit64 p, ls_bit64 n);

// 分配 96 字节格式化区：0 = 失败
ls_bit64 rt_p_scratch(){
    return ls_alloc(96);
}

open ls_bit64 ls_nprint_int(ls_bit64 x)
{
    ls_bit64 buf = rt_p_scratch();
    or (buf == 0) { return 0; };
    ls_bit64 n = rt_int_to_buf(buf, x);
    ls_print_str(buf, n);
    return n;
}

open ls_bit64 ls_nprint_uint(ls_bit64 x)
{
    ls_bit64 buf = rt_p_scratch();
    or (buf == 0) { return 0; };
    ls_bit64 n = rt_uint_to_buf(buf, x);
    ls_print_str(buf, n);
    return n;
}

open ls_bit64 ls_nprint_hex(ls_bit64 x)
{
    ls_bit64 buf = rt_p_scratch();
    or (buf == 0) { return 0; };
    ls_bit64 n = rt_hex_to_buf(buf, x);
    ls_print_str(buf, n);
    return n;
}

// 字符串写出（含长度，不要求 \0）
open ls_bit64 ls_nprint_strn(ls_bit64 s, ls_bit64 n)
{
    or (s == 0) { return 0; };
    ls_print_str(s, n);
    return n;
}

// 换行：等价 .s 版 ls_print_ln
open ls_bit64 ls_nprint_ln()
{
    ls_print_str("\n", 1);
    return 1;
}

// 输出到指定 fd（stderr = 2）
open ls_bit64 ls_nprint_int_to(ls_bit64 fd, ls_bit64 x)
{
    ls_bit64 buf = rt_p_scratch();
    or (buf == 0) { return 0; };
    ls_bit64 n = rt_int_to_buf(buf, x);
    ls_print_str_fd(fd, buf, n);
    return n;
}

// 无符号输出到指定 fd（.proof 段生成要用）
open ls_bit64 ls_nprint_uint_to(ls_bit64 fd, ls_bit64 x)
{
    ls_bit64 buf = rt_p_scratch();
    or (buf == 0) { return 0; };
    ls_bit64 n = rt_uint_to_buf(buf, x);
    ls_print_str_fd(fd, buf, n);
    return n;
}

open ls_bit64 ls_nprint_str_fd(ls_bit64 fd, ls_bit64 s, ls_bit64 n)
{
    or (s == 0) { return 0; };
    ls_print_str_fd(fd, s, n);
    return n;
}
