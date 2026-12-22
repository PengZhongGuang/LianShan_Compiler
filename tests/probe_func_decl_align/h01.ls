module m;
open ls_bit64 fwd(ls_bit64 x);
open ls_bit64 fwd(ls_bit64 x){ return x + 1; }
ls_bit64 main(){ return fwd(1) - 2; }
