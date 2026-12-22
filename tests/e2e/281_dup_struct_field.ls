// tests/e2e/281_dup_struct_field.ls
// 目的：结构体字段重名必须编译失败（2026-11-22 对齐 C）
// 期望编译失败

module main;
bitGroup S { ls_bit64 a; ls_bit64 a; }
ls_void f:() { }
