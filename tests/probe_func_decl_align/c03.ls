module m;
bitGroup P { ls_bit64 x; ls_bit64 y; }
open ls_bit64 f(P p){ return 1; }
ls_bit64 main(){ P v; v.x = 1; v.y = 2; return f(v); }
