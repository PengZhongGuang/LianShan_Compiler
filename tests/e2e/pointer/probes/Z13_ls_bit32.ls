module Z13_ls_bit32;
extern ls_void ls_print_int(ls_bit64 x);
ls_bit64 g(ls_bit32 *c[]){
 ls_bit32 *cc = c[0];
 ls_bit32 v = cc[0];
 ls_print_int(v);
 return 0;
}
ls_bit64 main(){
 ls_bit32 c0=3; ls_bit32 *c[1]; c[0]=&c0;
 g(c);
 return 0;
}
