module main;
ls_bit64 f(ls_bit64 a, ls_bit1_bit11_bit52 b){ return a + (ls_bit64)b; }
ls_bit64 main(){ return f(1, 2.0); }
