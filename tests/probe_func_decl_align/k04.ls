module m;
ls_bit64 f(ls_bit64 x){ or (x == 0) { return 100; } or (1) { } ; ls_bit64 t = x + 1; return t; }
ls_bit64 main(){ ls_bit64 r = f(1); return r; }
