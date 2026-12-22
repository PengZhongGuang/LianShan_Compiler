module P;
extern ls_void ls_print_int:(ls_bit64)x;
extern ls_bit64 ls_arena_init:(ls_bit64)s;
ls_bit64 fn1:(ls_bit64)x{
 return x + 1; }
ls_bit32 main:(){
 ls_arena_init:1048576;
 ls_bit64 (*fp)(ls_bit64) = fn1;
 ls_print_int:fp(5);
 return 0; }
