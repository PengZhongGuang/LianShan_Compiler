// tests/e2e/fullvalue/f01_local_array_var_idx.ls
//
// 回归：局部数组 + 变量下标
// 背景：优化报告曾误判「指针/成员/全局数组下标读写不一致，返回77」，
//       实为 333 & 0xFF 的 exit code 截断假象。本套件用 ls_printf 打印完整值。
// 期望输出：222
module main;
ls_bit64 test_arr:(ls_bit64)i{
    ls_bit64 a[8];
    a[0] = 111;
    a[1] = 222;
    return a[i];
}
ls_bit64 main:(){
    ls_bit64 _r = test_arr:1;
    ls_printf:("%d\n"), _r;
    return 0;
}
