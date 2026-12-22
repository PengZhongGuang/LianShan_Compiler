module m;
bitGroup P { ls_bit64 x; ls_bit64 y; }
P mkp(ls_bit64 a){ P v; v.x = a; v.y = a * 2; return v; }
ls_void use(ls_bit64 z){ }
ls_bit64 two(ls_bit64 a){ use(a); P q = mkp(a); return q.x; }
ls_bit64 main(){ return two(3); }
