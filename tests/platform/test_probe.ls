// tests/platform/test_probe.ls
// 连山平台探针自测：探测 → 打印 → 生成 → 落盘
//
// 注意：连山字符串字面量不保证 \0 结尾，统一用 say(s, n) 显式给长度。

module main;

import ls_probe;
import ls_function_generation;


extern ls_bit64 ls_print_int:(ls_bit64)v;

ls_bit64 main:(){
    ls_print_str:"=== 连山平台探针 ===\n", 27;

    ls_plat_probe_all:;

    ls_bit64 sb = ls_plat_probe_syscall_bits:;
    ls_print_str:"syscall bits: ", 14;
    ls_print_int:sb;
    ls_print_str:"\n", 1;

    ls_bit64 cb = ls_plat_probe_cpu_bits:;
    ls_print_str:"cpu bits:     ", 14;
    ls_print_int:cb;
    ls_print_str:"\n", 1;

    ls_print_str:"SSE2  : ", 8;
    /* ★ 2026-12-07 新铁律：实参里禁止嵌套调用 → 先存变量再传 */
    ls_bit64 pv1 = ls_plat_has_feature:0;
    ls_print_int:pv1;
    ls_print_str:"\n", 1;

    ls_print_str:"SSE4.2: ", 8;
    /* ★ 2026-12-07 新铁律：实参里禁止嵌套调用 → 先存变量再传 */
    ls_bit64 pv2 = ls_plat_has_feature:4;
    ls_print_int:pv2;
    ls_print_str:"\n", 1;

    ls_print_str:"AVX2  : ", 8;
    /* ★ 2026-12-07 新铁律：实参里禁止嵌套调用 → 先存变量再传 */
    ls_bit64 pv3 = ls_plat_has_feature:6;
    ls_print_int:pv3;
    ls_print_str:"\n", 1;

    ls_print_str:"POPCNT: ", 8;
    /* ★ 2026-12-07 新铁律：实参里禁止嵌套调用 → 先存变量再传 */
    ls_bit64 pv4 = ls_plat_has_feature:11;
    ls_print_int:pv4;
    ls_print_str:"\n", 1;

    ls_print_str:"\n=== 生成模块 ===\n", 22;
    ls_gen_dump:;

    return 0;
}
