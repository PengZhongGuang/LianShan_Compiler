module F2;
extern ls_void ls_print_int(ls_bit64 x);
bitGroup buf { ls_bit64 len; ls_bit8 a; }
ls_bit64 f(buf *b, ls_bit16 *c[]){
 b.len = 4;
 c[0] = 5;
 return 0;
}
ls_bit64 main(){
 buf b; b.len=9; ls_bit16 c0=3; ls_bit16 *c[1]; c[0]=&c0;
 f(&b, c);
 ls_print_int(b.len);
 return 0;
}
