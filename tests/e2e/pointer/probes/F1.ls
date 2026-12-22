module F1;
extern ls_void ls_print_int(ls_bit64 x);
ls_bit64 f(ls_bit16 *a, ls_bit16 *c[]){
 a = 5;
 c[0] = 5;
 ls_print_int(a);
 ls_print_int(c[0]);
 return 0;
}
ls_bit64 main(){
 ls_bit16 v=5; ls_bit16 c0=3; ls_bit16 *c[1]; c[0]=&c0;
 f(&v, c);
 ls_print_int(v); ls_print_int(c[0]);
 return 0;
}
