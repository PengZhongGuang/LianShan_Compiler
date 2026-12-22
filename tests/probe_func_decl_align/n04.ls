module main;
bitGroup P { ls_bit64 a; }
ls_void f(P p){ }
ls_void g(P q){ f(q); }
ls_bit64 main(){ P v; v.a = 1; g(v); return 0; }
