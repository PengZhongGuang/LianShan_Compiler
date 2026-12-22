module Z2;
extern ls_void ls_print_int(ls_bit64 x);
ls_bit64 g(ls_bit16 *c[]){
 ls_bit16 *cc = c[0];
 ls_print_int(cc[0]);
 return 0;
}
ls_bit64 main(){
 ls_bit16 c0=3; ls_bit16 *c[1]; c[0]=&c0;
 g(c);
 ls_print_int(c0);
 return 0;
}
