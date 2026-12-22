module A7;
extern ls_void ls_print_int(ls_bit64 x);
ls_bit64 f(ls_bit16 a){
 ls_bit8 n = a;
 ls_bit64 w = a;
 ls_print_int(n); ls_print_int(w);
 return 0;
}
ls_bit64 main(){ ls_bit16 a=300; f(a); return 0; }
