module m;
open ls_bit64 f(ls_bit64 x){
  or (x == 0) { return 100; }
  or (1) { }
  ;
  return 101;
}
ls_bit64 main(){ ls_bit64 a = f(0); ls_bit64 b = f(1); return a; }
