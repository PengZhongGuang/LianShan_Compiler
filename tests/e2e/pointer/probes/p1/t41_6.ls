module P;
extern ls_void ls_print_int(ls_bit64 x);
extern ls_bit64 ls_arena_init(ls_bit64 s);

ls_bit64 main(){
 ls_bit16 a = 1;
 ls_bit16 *p = &a; ls_bit16 *p2 = a; ls_bit16 **p6 = *p2;
 return 0;
}
