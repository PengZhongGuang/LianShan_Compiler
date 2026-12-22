// tests/e2e/pointer/probe_double_ptr_param.ls
// 目的：复现 docs/数组能力_连山vsC对照表.md §6.13.1
//   T **pp 形参里 pp[i] 的结果类型应为 T*（2026-11-28 已修）
// C（clang -O0）：编译通过，x[0] = 31
// 期望退出码：31（2026-11-28 已修：pp[i] 现在正确得到 T*）
module main;

ls_void inner:(ls_bit64*)p { p[0] = 31; }

ls_void outer:(ls_bit64**)pp { inner:pp[0]; }

ls_bit64 main:() {
    ls_bit64 x[2];
    x[0] = 0;
    ls_bit64 *a[2];
    a[0] = &x[0];
    outer:a;
    return x[0];
}
