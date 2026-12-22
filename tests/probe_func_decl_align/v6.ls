module main;
bitGroup P { ls_bit64 x; ls_bit64 y; }
P mk(ls_bit64 a){ P v; v.x = a; v.y = a + 1; return v; }
ls_bit64 getx(P p){ return p.x; }
ls_bit64 main(){ return getx(mk(1)); }
