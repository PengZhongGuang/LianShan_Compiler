module main;
ls_bit64 g(ls_bit64 x){ ls_bit64 t = x; return t; }
ls_bit64 f(ls_bit64 x){ return g(x); }
ls_bit64 main(){ return f(0); }
