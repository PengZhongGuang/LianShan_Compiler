module P;
extern ls_void ls_print_int(ls_bit64 x);
ls_bit64 main(){
 ls_bit16 a = 1;
 ls_bit16 *p = &a;
 ls_bit16 *p2 = a;
 ls_bit16 *p3 = &p2;
 ls_bit16 *p4 = p2;
 ls_bit16 *p5 = *p2;
 ls_bit16 **p6 = *p2;
 ls_bit16 **p7 = &p2;
 ls_bit16 **p8 = p2;
 return 0;
}
