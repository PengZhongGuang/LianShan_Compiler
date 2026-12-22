// tests/e2e/285_dup_enum_vs_global_var.ls
// 目的：枚举成员与全局变量撞名必须编译失败（2026-11-22 对齐 C）
// 期望编译失败

module main;
ls_bit64 g;
bitSort G { g = 5 }
ls_void f:() { }
