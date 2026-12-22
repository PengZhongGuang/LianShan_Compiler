module S2;
extern ls_void ls_print_int(ls_bit64 x);
ls_bit64 f(ls_bit16 *a){
 ls_bit16 aa = a;
 ls_print_int(aa);
 return 0;
}
ls_bit64 main(){ ls_bit16 a=5; f(&a); return 0; }
