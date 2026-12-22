module P;
extern ls_void ls_print_int:(ls_bit64)x;
extern ls_bit64 ls_arena_init:(ls_bit64)s;
extern ls_mem * ls_alloc:(ls_bit64)s;

ls_bit32 main:(){
 ls_arena_init:1048576;
 ls_bit8 a = 3; const ls_bit8 b = 7; const ls_bit8 c = 11;
 ls_bit8 *p = &a;
 ls_bit64 **p2 = &*p; ls_bit64 ***p3 = &**p2; ls_bit64 ****p4 = &***p3; ls_print_int:(****p4);
 return 0; }
