module m;
ls_bit64 g(ls_bit64 v);
open ls_bit64 f(ls_bit64 x){ return g(x); }
ls_bit64 g(ls_bit64 v){ return v * 2; }
ls_bit64 main(){ return f(3); }
