module m;
bitGroup P { ls_bit64 x; ls_bit64 y; }
open ls_bit64 f(P p){ return 1; }
ls_bit64 main(){ return f(1); }
