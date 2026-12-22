module D1;
extern ls_void ls_print_int(ls_bit64 x);
bitGroup buf { ls_bit64 len; ls_bit8 a; }
ls_bit64 f(ls_bit16 a, buf b, ls_bit16 c[]){
 ls_bit16 *aa; buf *bb; ls_bit16 *cc;
 aa = &a; bb = &b; cc = &c[0];
 *aa = 1; bb.len = 7; cc[0] = 8;
 ls_print_int(a); ls_print_int(bb.len); ls_print_int(cc[0]);
 return 0;
}
ls_bit64 main(){ ls_bit16 a=5; buf b; b.len=9; ls_bit16 c[5]; c[0]=3; f(a,b,c); ls_print_int(a); ls_print_int(b.len); ls_print_int(c[0]); return 0; }
