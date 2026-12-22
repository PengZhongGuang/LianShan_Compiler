module S7;
extern ls_void ls_print_int(ls_bit64 x);
ls_bit64 f(ls_bit16 *c[]){
 ls_bit16 *cc = c[0];      // 读出来应该是 &c0
 ls_bit16 v = cc[0];
 ls_print_int(v);
 return 0;
}
ls_bit64 main(){ ls_bit16 c0=3; ls_bit16 *c[1]; c[0]=&c0; f(c); return 0; }
