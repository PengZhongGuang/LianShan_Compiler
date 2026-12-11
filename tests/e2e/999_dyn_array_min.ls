// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/999_dyn_array_min.ls
// 期望退出码：42
//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

extern ls_mem *ls_alloc(ls_bit64 n);
extern ls_bit64 ls_arena_init:(ls_bit64)size;

ls_bit64 main(){
    ls_arena_init:8388608;   // ★ 加这行

    ls_mem *block = ls_alloc(80);
    ls_bit64 *arr = block;
    arr[0] = 10;
    arr[1] = 20;
    arr[2] = 12;
    return arr[0] + arr[1] + arr[2];   // 42
}