// tests/e2e/pointer/probe_ptr_array_param.ls
// 目的：复现 docs/数组能力_连山vsC对照表.md §6.14.1 / §6.16
//   指针数组形参 T *a[N] 里 a[i][j] 曾报 指针必须是1-dim下标（2026-11-28 已修）
// C（clang -O0）：编译通过，y[1] = 64
// 期望退出码：64（2026-11-28 已修：指针数组 a[i][j] 可用）
module main;

ls_void k:(ls_bit64*)a[3] { a[0][1] = 64; }

ls_bit64 main:() {
    ls_bit64 y[2];
    y[0] = 0;
    y[1] = 0;
    ls_bit64 *pa[3];
    pa[0] = &y[0];
    k:pa;
    return y[1];
}
