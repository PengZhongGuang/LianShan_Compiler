module m;
open ls_bit64 f(ls_bit64 x){
  or (x == 0) { return 100; }
  or (1) { }
  ;
  return 0;
}
ls_bit64 main(){ return f(0); }
