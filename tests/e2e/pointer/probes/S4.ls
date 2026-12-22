module S4;
extern ls_void ls_print_int(ls_bit64 x);
ls_bit64 f(ls_bit16 *a){
 ls_bit64 *bb = a;    // ls_bit64* = ls_bit16*  ← 宽度不同
 *bb = 123456;
 return 0;
}
ls_bit64 main(){ ls_bit16 a=5; f(&a); ls_print_int(a); return 0; }
