module main;
bitGroup P { ls_bit64 x; }
P mk(ls_bit64 a){ P v; v.x = a; return v; }
ls_bit64 main(){ P r = mk(1); return r.x; }
