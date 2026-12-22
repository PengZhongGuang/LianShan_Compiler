// tests/e2e/array/probe_local_double_ptr.ls
// 目的：复现 docs/数组能力_连山vsC对照表.md §6.15.1
//   局部 T **p 的 p[i][j] 报 指针下标太多dims
// C（clang -O0）：编译通过
// 期望编译失败（2026-11-28 复核：局部 T** 互赋仍被指针铁律拦截，属设计）
module main;

ls_bit64 main:() {
    ls_bit64 x[2];
    x[0] = 7;
    x[1] = 8;
    ls_bit64 *t[2];
    t[0] = &x[0];
    t[1] = &x[1];
    ls_bit64 **a;
    a = t;
    return a[0][0] - 7;
}
