module main;
// ============================================================
// h1_compat/t01_load_store_at.ls —— h1 兼容层：下标读/写单元
// ============================================================
// 目的：锁死「h1 兼容层」——`*_load_at`/`*_store_at` 用指针算术
//   (base + i*8) 绕开 h1 的数组下标折叠缺陷。
// 断言：下标 i **不被折叠成 0**。即向 index i 写不同值后读回，
//   必须是「各自 i 位置的值」，而不是全部读到第 0 项。
//
// 覆盖：单元数 0 / 1 / 多，连续下标，间隔下标。
// 输出（每行一个，供 runner 精确比对）：
// ============================================================
extern ls_bit64 ls_print_int(ls_bit64 x);
extern ls_bit64 ls_print_ln();

// 直接模拟兼容层写法：传基址 + 下标，内部用指针算术
ls_bit64 my_store_at(ls_bit64 base, ls_bit64 i, ls_bit64 v){
    ls_bit64 cur = base + i * 8;
    ls_bit64 *pp[] = cur;
    pp[0] = v;
    return 0;
}
ls_bit64 my_load_at(ls_bit64 base, ls_bit64 i){
    ls_bit64 cur = base + i * 8;
    ls_bit64 *pp[] = cur;
    return pp[0];
}

ls_bit64 main(){
    ls_bit64 buf[16];

    // --- 单元数 0：写 [0]，读 [0] ---
    my_store_at(&buf, 0, 1000);
    ls_print_int(my_load_at(&buf, 0)); ls_print_ln();     // 1000

    // --- 单元数 1：写 [1]，读 [1]（关键：不是读到 [0]）---
    my_store_at(&buf, 1, 2000);
    ls_print_int(my_load_at(&buf, 1)); ls_print_ln();     // 2000

    // --- 多单元 + 连续下标：写 [0..4] 各不同值，逐个读回 ---
    my_store_at(&buf, 0, 10);
    my_store_at(&buf, 1, 11);
    my_store_at(&buf, 2, 12);
    my_store_at(&buf, 3, 13);
    my_store_at(&buf, 4, 14);
    ls_print_int(my_load_at(&buf, 0)); ls_print_ln();     // 10
    ls_print_int(my_load_at(&buf, 1)); ls_print_ln();     // 11
    ls_print_int(my_load_at(&buf, 2)); ls_print_ln();     // 12
    ls_print_int(my_load_at(&buf, 3)); ls_print_ln();     // 13
    ls_print_int(my_load_at(&buf, 4)); ls_print_ln();     // 14

    // --- 间隔下标（非连续）：写 [0]/[7]/[15] ---
    my_store_at(&buf, 0, 100);
    my_store_at(&buf, 7, 700);
    my_store_at(&buf, 15, 1500);
    ls_print_int(my_load_at(&buf, 0)); ls_print_ln();     // 100
    ls_print_int(my_load_at(&buf, 7)); ls_print_ln();     // 700
    ls_print_int(my_load_at(&buf, 15)); ls_print_ln();    // 1500

    return 0;
}
