module P;
extern ls_void ls_print_int:(ls_bit64)x;
extern ls_bit64 ls_arena_init:(ls_bit64)s;
extern ls_bit8 * mkptr:(ls_bit8*)x;
ls_bit32 main:(){
 ls_arena_init:1048576;
 ls_bit8 a = 3;
 ls_bit8 *p = &a;
 ls_bit8 *q = mkptr:(&a);
 ls_print_int:q[0];
 return 0; }
