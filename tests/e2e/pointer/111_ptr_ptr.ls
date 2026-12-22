// 测试：多级指针
// 期望退出码：42

module main;

extern ls_bit64 ls_arena_init:(ls_bit64)size;
extern ls_bit64 ls_alloc:(ls_bit64)n;

ls_bit64 main:(){
    ls_arena_init:1048576;

    /* 分配 8 字节，存一个地址 */
    ls_bit64 inner = ls_alloc:8;
    ls_bit64 **outer = ls_alloc:8;

    /* *(outer) = inner */
    *outer = inner;

    /* **(outer) = 42 */
    **outer = 42;

    return **outer;
}