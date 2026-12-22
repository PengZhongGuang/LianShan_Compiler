module P;
extern ls_void ls_print_int:(ls_bit64)x;
extern ls_bit64 ls_arena_init:(ls_bit64)s;
extern ls_bit64 * fn2:();
ls_bit32 main:(){
 ls_arena_init:1048576;
 ls_bit64 *(*fp)() = fn2;
 ls_print_int:1;
 return 0; }
