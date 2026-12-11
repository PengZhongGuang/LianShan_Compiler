// ============================================================
// c06_array_mem.ls —— 数组 / 内存 / 模块 / 引入
// ============================================================
// 覆盖：
//   1. 模块级数组声明（ls_bit64 g[N]）
//   2. 局部数组声明 + 下标读写
//   3. 数组遍历填充与求和
//   4. ls_alloc 动态内存 + 通过指针读写
//   5. ls_alloc 出来的内存当数组用
//   6. const 参与运算（跨模块 const 见 c07_module）
//   8. 数组与循环结合（冒泡排序）
// 期望退出码：100
// ============================================================

module main;

extern ls_bit64 ls_arena_init(ls_bit64 size);
extern ls_bit64 ls_alloc (ls_bit64 n);

// 跨模块 const 的替代：本模块定义同义常量（保持用例自包含）
open const ls_bit64 LS_OK = 0;
open const ls_bit64 LS_ERR_OOM = 2;

// 模块级数组（import 方不可见，本模块内可用）
ls_bit64 g_arr[4];

ls_bit64 main(){
    ls_arena_init(1048576);

    // --- 局部数组 ---
    ls_bit64 arr[5];
    ls_bit64 i = 0;
    loop (; i < 5 ; i = i + 1 ; ;) {
        arr[i] = i * 2;          // 0 2 4 6 8
    };
    ls_bit64 sum = 0;
    i = 0;
    loop (; i < 5 ; i = i + 1 ; ;) {
        sum = sum + arr[i];      // 20
    };

    // --- 模块级数组 ---
    g_arr[0] = 1;
    g_arr[1] = 2;
    g_arr[2] = 3;
    g_arr[3] = 4;
    sum = sum + g_arr[0] + g_arr[1] + g_arr[2] + g_arr[3];   // 30

    // --- 动态内存（ls_alloc 8 字节 * 4）---
    ls_bit64 *mem = ls_alloc(32);
    mem[0] = 100;
    mem[1] = 200;
    mem[2] = 300;
    mem[3] = 400;
    sum = sum + mem[0] + mem[1] + mem[2] + mem[3];           // 1030

    // --- 跨模块 const ---
    sum = sum + LS_OK;                                        // +0
    sum = sum + LS_ERR_OOM;                                   // +2 = 1032

    // --- 冒泡排序 ---
    ls_bit64 b[5];
    b[0] = 5;
    b[1] = 2;
    b[2] = 4;
    b[3] = 1;
    b[4] = 3;
    ls_bit64 x = 0;
    loop (; x < 4 ; x = x + 1 ; ;) {
        ls_bit64 y = 0;
        loop (; y < 4 - x ; y = y + 1 ; ;) {
            or (b[y] > b[y + 1]) {
                ls_bit64 t = b[y];
                b[y] = b[y + 1];
                b[y + 1] = t;
            };
        };
    };
    // 排序后：1 2 3 4 5
    sum = sum + b[0] * 10000;                                 // 11032

    return sum - 10932;                                       // 100
}
