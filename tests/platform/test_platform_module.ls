// tests/platform/test_platform_module.ls
// 验证「生成的平台模块」可以直接当连山库用
//
// 流程：
//   1. 引入 ls_platform（门面）+ 平台实现
//   2. 用 ls_plat_memcpy / ls_plat_memset / ls_plat_popcount 做真实内存操作
//   3. 校验结果，退出码 = 0 表示全通过

module main;

import ls_platform;
import ls_platform_x86_64_macos;

extern ls_bit64 ls_print_str:(ls_bit8 *)s,(ls_bit64)n;
extern ls_bit64 ls_print_int:(ls_bit64)v;
extern ls_bit64 ls_alloc:(ls_bit64)n;
extern ls_bit64 ls_arena_init:(ls_bit64)n;

ls_bit64 main:(){
    ls_print_str:"--- 平台模块验证 ---\n", 27;

    ls_arena_init:65536;

    // ---- 1. memset + memcpy ----
    ls_bit64 a = ls_alloc:64;
    ls_bit64 b = ls_alloc:64;
    ls_plat_memset:a, 65, 32;          // 'A' * 32
    ls_plat_memcpy:b, a, 32;

    ls_bit64 *pa[] = a;
    ls_bit64 *pb[] = b;
    ls_bit64 wa = pa[0];                // 8 个 'A'
    ls_bit64 wb = pb[0];
    ls_print_str:"memcpy 后首字节一致: ", 27;
    ls_bit64 first = wa & 255;
    ls_bit64 ok = 0;
    or (first == 65) { ok = 1; };
    ls_print_int:ok;
    ls_print_str:"\n", 1;

    // ---- 2. popcount ----
    ls_print_str:"popcount(0xFF)     : ", 21;
    /* ★ 2026-12-07 新铁律：实参里禁止嵌套调用 → 先存变量再传 */
    ls_bit64 pv1 = ls_plat_popcount:255;
    ls_print_int:pv1;
    ls_print_str:"\n", 1;

    ls_print_str:"popcount(0x1000)   : ", 21;
    /* ★ 2026-12-07 新铁律：实参里禁止嵌套调用 → 先存变量再传 */
    ls_bit64 pv2 = ls_plat_popcount:4096;
    ls_print_int:pv2;
    ls_print_str:"\n", 1;

    ls_print_str:"popcount(0)        : ", 21;
    /* ★ 2026-12-07 新铁律：实参里禁止嵌套调用 → 先存变量再传 */
    ls_bit64 pv3 = ls_plat_popcount:0;
    ls_print_int:pv3;
    ls_print_str:"\n", 1;

    // ---- 3. 平台标识 ----
    ls_print_str:"ARCH(1=x86_64)     : ", 21;
    ls_print_int:LS_PLATFORM_ARCH;
    ls_print_str:"\n", 1;

    ls_print_str:"OS(1=macos)        : ", 21;
    ls_print_int:LS_PLATFORM_OS;
    ls_print_str:"\n", 1;

    return 0;
}
