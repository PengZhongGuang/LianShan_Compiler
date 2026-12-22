module W6;
extern ls_void ls_print_int(ls_bit64 x);
bitGroup buf { ls_bit64 len; ls_bit8 a; }
ls_bit64 main(){
 buf b; b.len=9; b.a=1;
 buf *bb = &b;
 ls_bit16 *p16 = bb;
 ls_print_int(p16[0]);
 return 0;
}
