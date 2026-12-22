module main;
bitGroup P { ls_bit64 a; ls_bit64 b; }
P mk(ls_bit64 n){ P v; v.a = n; v.b = n + 10; return v; }
ls_bit64 main(){ P r = mk(1); ls_bit64 t = r.b; return r.a + 0; }
