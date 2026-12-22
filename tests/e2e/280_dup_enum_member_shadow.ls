// tests/e2e/280_dup_enum_member_shadow.ls
// 目的：bitSort 成员名遮蔽枚举名（9.8.5）必须编译失败（2026-11-22 对齐 C）
// 期望编译失败

module main;
bitSort A { X = 1 }
bitSort B { A = 2 }
ls_void f:() { }
