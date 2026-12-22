// tests/e2e/284_dup_func_redef.ls
// 目的：函数定义两遍（同返回类型）必须编译失败（2026-11-22 对齐 C）
// 期望编译失败

module main;
ls_void f:() { }
ls_void f:() { }
