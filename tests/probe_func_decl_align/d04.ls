module m;
ls_bit64 gx = 5;
open ls_bit64 getg(){ return gx; }
ls_bit64 main(){ return getg(); }
