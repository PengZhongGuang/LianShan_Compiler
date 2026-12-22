// 基本类型指针（单级）· 返回指针的函数指针
module P;
extern ls_void ls_print_int(ls_bit64 x);
extern ls_bit64 ls_arena_init(ls_bit64 s);
extern ls_bit64 ls_alloc(ls_bit64 n);
ls_bit32 *f2(){ ls_bit32 *q = ls_alloc(4); q[0]=3; return q; }
ls_bit32 main(){
 ls_arena_init(1048576);
 ls_bit32 *(*fp)() = f2;
 return 0; }
