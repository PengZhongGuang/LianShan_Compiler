// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/069_alloc.ls
// 测试：动态内存分配
// 期望退出码：1

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

extern ls_bit64 ls_arena_init:(ls_bit64)size;
extern ls_bit64 ls_alloc:(ls_bit64)n;

ls_bit64 main(){
    ls_arena_init:4096;
    ls_bit64 p = ls_alloc:16;
    or (p != 0) {
        return 1;
    } or (1) {
        return 0;
    };
}
