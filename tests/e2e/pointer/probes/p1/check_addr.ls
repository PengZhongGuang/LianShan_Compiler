module P;
extern ls_void ls_print_int(ls_bit64 x);
ls_bit64 main(){
 ls_bit16 a = 1;
 ls_bit16 *p = &a;
 ls_bit64 w = p[0];
 ls_print_int(w);
 p[0] = 7;
 ls_print_int(a);
 return 0;
}
