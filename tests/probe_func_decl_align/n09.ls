module main;
ls_bit64 f(ls_bit64 x){ return x; }
ls_bit64 main(){ ls_mem p = ls_alloc(0); return f(p); }
