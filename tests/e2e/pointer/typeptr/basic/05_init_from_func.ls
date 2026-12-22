module P;
extern ls_void ls_print_int(ls_bit64 x);
extern ls_bit64 ls_arena_init(ls_bit64 s);
ls_bit32 *retptr(ls_bit32 *x){ return x; }
ls_bit32 main(){
 ls_arena_init(1048576);
 ls_bit8 a = 3;
 ls_bit32 *p = &a;
 ls_bit32 *q = retptr(p);
 ls_print_int(q[0]);
 return 0; }
