module T6;
extern ls_void ls_print_int(ls_bit64 x);
ls_bit64 g(ls_bit16 *c[]){
 ls_bit16 *v = c[0];
 ls_print_int(v[0]);
 return 0;
}
ls_bit64 main(){
 ls_bit16 a1 = 3;
 ls_bit16 a2 = 4;
 ls_bit16 *c[2];
 c[0] = &a1;
 c[1] = &a2;
 g(c);
 return 0;
}
