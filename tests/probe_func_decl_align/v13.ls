module main;
bitGroup B { ls_bit64 a; ls_bit64 b; }
B mk(ls_bit64 n){ B v; v.a = n; v.b = n + 10; return v; }
ls_bit64 main(){ B r = mk(1); return r.a; }
