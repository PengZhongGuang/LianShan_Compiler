module m;
open ls_bit64 r01(ls_bit64 n){ or (n == 0) { return 0; } or (1) { } ; return r01(n - 1) + n; }
ls_bit64 main(){ return r01(5); }
