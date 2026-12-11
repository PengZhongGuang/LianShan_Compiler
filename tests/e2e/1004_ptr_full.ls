// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/1004_ptr_full.ls
// 期望退出码：30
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

extern ls_mem *ls_alloc(ls_bit64 n);
extern ls_bit64 ls_arena_init:(ls_bit64)size;

bitGroup Point {
    ls_bit64 x;
    ls_bit64 y;
}

ls_bit64 main(){
        ls_arena_init:8388608;   // ★ 加这行

    ls_mem *block = ls_alloc(80);
    
    // T *p
    ls_bit64 *p = block;
    p[0] = 10;
    p[1] = 20;
    
    // T arr[]（等价 T *arr）
    ls_bit64 arr[] = block;
    arr[2] = 12;
    arr[3] = 8;
    
    // 指针解引用
    *p = *p + 1;    // p[0] = 11
    
    return p[0] + p[1] + arr[2] + arr[3] - 21;   // 11 + 20 + 12 + 8 - 21 = 30
}