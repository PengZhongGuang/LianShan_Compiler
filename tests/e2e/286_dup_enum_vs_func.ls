// tests/e2e/286_dup_enum_vs_func.ls
// 目的：枚举成员与函数撞名必须编译失败（2026-11-22 对齐 C）
// 期望编译失败

module main;
ls_void h:() { }
bitSort H { h = 5 }
ls_void f:() { }
