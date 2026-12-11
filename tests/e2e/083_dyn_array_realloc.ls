// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/083_dyn_array_realloc.ls
// 测试：动态数组 realloc
// 期望退出码：44

// ============================================================
// ⚠️ BUG 记录（2026-11-08 修复，详见 memory/2026-11-08.md）
//
// 现象：连山版 ir_ls 处理本文件时死循环，CPU 100% 卡死机器（曾导致电脑死机重启）。
//
// 根因（`ls_bit64` 无符号陷阱，MEMORY.md 第 20.2 条）：
//   动态数组 T arr[] 的 array_size 哨兵值是 -1，
//   但 `ls_bit64` 是无符号的，`array_size > 0` 判断恒真，
//   于是进入「静态数组清零点」分支，
//   `loop (; ci < array_size ; ;)` 要循环 2^64-1 次 = 死循环。
//
// 修复（src/ir_ls/ir.ls，三处）：
//   1. build_var_decl: array_size 改 ls_bit64_symbol
//   2. build_var_decl: 新增 array_size == -1 分支（动态数组 = 指针语义，先清零再赋值）
//   3. build_subscript: 新增 is_ptr && n_dims==0 分支（addr = base + idx*8）
//
// 教训：任何可能存 -1 哨兵的变量，一律用 ls_bit64_symbol 接收。
// ============================================================
//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

extern ls_bit64 ls_arena_init:(ls_bit64)size;
extern ls_bit64 ls_alloc:(ls_bit64)n;
extern ls_bit64 ls_realloc:(ls_bit64)p,n:(ls_bit64)n;

ls_bit64 main(){
    ls_arena_init:1048576;
    ls_bit64 arr[];
    arr = ls_alloc:64;
    arr[0] = 100;
    arr[1] = 200;
    arr = ls_realloc:arr,n:128;
    return arr[0] + arr[1];   // 300，exit 截断为 44
}