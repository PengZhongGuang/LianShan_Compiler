module m;
bitGroup P { ls_bit64 x; }
open ls_bit64 f(P *p){ return p->x; }
ls_bit64 main(){ P v; v.x = 7; return f(&v); }
