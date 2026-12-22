module m;
bitGroup P { ls_bit64 x; }
bitGroup P mk(){ P v; v.x = 3; return v; }
ls_bit64 main(){ P r = mk(); return r.x; }
