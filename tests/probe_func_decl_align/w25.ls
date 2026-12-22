module main;
ls_bit64 f(ls_bit64 x);
ls_bit64 f(ls_bit64 x){ ls_bit64 t = x + 1; return t; }
ls_bit64 main(){ return f(0); }
