module m;
bitGroup P { ls_bit64 x; }
ls_void h(P p){ }
ls_bit64 main(){ P v; v.x = 1; h(v); return 0; }
