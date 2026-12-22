module m;
open ls_bit64 f(ls_bit64 x);
ls_bit64 f(ls_bit64 x){
  ls_bit64 y = x;
  or (y == 0) { return 100; }
  or (1) { }
  ;
  return 99;
}
ls_bit64 main(){ return f(0); }
