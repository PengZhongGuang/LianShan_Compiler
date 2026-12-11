// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/070_alloc_multi.ls
// 测试：多次分配
// 期望退出码：3

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

extern ls_bit64 ls_arena_init:(ls_bit64)size;
extern ls_bit64 ls_alloc:(ls_bit64)n;
extern ls_bit64 ls_arena_used();

ls_bit64 main(){
    ls_arena_init:4096;
    ls_bit64 p1 = ls_alloc:8;
    ls_bit64 p2 = ls_alloc:8;
    ls_bit64 p3 = ls_alloc:8;
    or (p1 != 0 && p2 != 0 && p3 != 0 && p1 != p2 && p2 != p3) {
        return 3;
    } or (1) {
        return 0;
    };
}
