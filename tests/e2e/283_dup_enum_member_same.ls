// tests/e2e/283_dup_enum_member_same.ls
// 目的：同 bitSort 内成员写两遍必须编译失败（2026-11-22 对齐 C）
// 期望编译失败

module main;
bitSort S { A = 1, A = 2 }
ls_void f:() { }
