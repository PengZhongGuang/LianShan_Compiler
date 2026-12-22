module m;
bitGroup P { ls_bit64 x; }
ls_bit64 main(){ P r; r.x = 9; return r.x; }
