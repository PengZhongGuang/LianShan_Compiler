module main;
ls_bit64 f(ls_bit64 x){
  ls_bit64 t = x + 1;
  or (t == 0) { return 7; }
  or (1) { }
  ;
  return t;
}
ls_bit64 main(){ ls_bit64 r = f(0); return r; }
