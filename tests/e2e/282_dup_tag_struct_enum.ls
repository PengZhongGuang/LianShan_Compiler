// tests/e2e/282_dup_tag_struct_enum.ls
// 目的：结构体名与枚举名撞车必须编译失败（2026-11-22 对齐 C）
// 期望编译失败

module main;
bitGroup T { ls_bit64 a; }
bitSort T { X = 1 }
ls_void f:() { }
