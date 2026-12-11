// 复现：ls_mem *a = ls_alloc(32);  曾导致 40GB OOM 死循环
module main;
extern ls_bit64 ls_arena_init(ls_bit64 n);
extern ls_mem *ls_alloc(ls_bit64 n);
ls_bit64 main(){
    ls_arena_init(1048576);
    ls_mem *a = ls_alloc(32);
    return 0;
}
