module P;
extern ls_void ls_print_int(ls_bit64 x);
extern ls_bit64 ls_arena_init(ls_bit64 s);
ls_bit32 main(){
 ls_arena_init(1048576);
 ls_bit8  a = 3;
 ls_bit16 b = 7;
 ls_bit32 c = 11;
 ls_bit64 d = 13;
 ls_bit32 *p = &a;
 ls_mem *m = p; ls_bit32 *q = m; ls_print_int(q[0]);
 return 0; }
