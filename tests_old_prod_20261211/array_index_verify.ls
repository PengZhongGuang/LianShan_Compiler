module main;
extern ls_bit64 ls_print_int(ls_bit64 x);
extern ls_bit64 ls_print_ln();
bitGroup Buf { ls_bit64 k[8]; }
ls_bit64 garr[8];
ls_bit64 t1(ls_bit64 i){ ls_bit64 a[8]; a[0]=111;a[1]=222;a[2]=333; return a[i]; }
ls_bit64 t3(ls_bit64 *a, ls_bit64 i){ a[0]=111;a[1]=222;a[2]=333; return a[i]; }
ls_bit64 t4(ls_bit64 i){ ls_bit64 x[8]; ls_bit64 *a=&x; a[0]=111;a[1]=222;a[2]=333; return a[i]; }
ls_bit64 t2(ls_bit64 i){ Buf b; b.k[0]=111;b.k[1]=222;b.k[2]=333; return b.k[i]; }
ls_bit64 t6(ls_bit64 i){ garr[0]=111;garr[1]=222;garr[2]=333; return garr[i]; }
ls_bit64 t2c(){ Buf b; b.k[2]=333; return b.k[2]; }
ls_bit64 t6c(){ garr[2]=333; return garr[2]; }
ls_bit64 main(){
    ls_bit64 x[8]; ls_bit64 *buf=&x;
    ls_print_int(t1(2)); ls_print_ln();
    ls_print_int(t3(buf,2)); ls_print_ln();
    ls_print_int(t4(2)); ls_print_ln();
    ls_print_int(t2(2)); ls_print_ln();
    ls_print_int(t6(2)); ls_print_ln();
    ls_print_int(t2c()); ls_print_ln();
    ls_print_int(t6c()); ls_print_ln();
    // 多索引 t3/t4
    ls_print_int(t3(buf,0)); ls_print_ln();
    ls_print_int(t4(1)); ls_print_ln();
    return 0;
}
