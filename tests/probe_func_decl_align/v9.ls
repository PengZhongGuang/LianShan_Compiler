module main;
bitGroup P { ls_bit64 a; ls_bit64 b; ls_bit64 c; }
P mk(ls_bit64 n){ P v; v.a = n; v.b = n + 10; v.c = n + 20; return v; }
ls_bit64 main(){ P r = mk(1); return r.c; }
