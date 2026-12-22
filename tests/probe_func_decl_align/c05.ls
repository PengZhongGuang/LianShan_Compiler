module m;
open ls_bit64 f(ls_bit64 *p){ return *p; }
ls_bit64 main(){ ls_mem m = ls_alloc(8); *m = 3; return f(m); }
