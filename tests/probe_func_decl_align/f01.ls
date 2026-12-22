module m;
bitGroup P { ls_bit64 x; }
bitGroup mk(){ P v; v.x = 3; return v; }
ls_bit64 main(){ bitGroup P r = mk(); return r.x; }
