module main;
bitGroup P { ls_bit64 a; ls_bit64 b; }
P mk(){ P v; v.a = 1; v.b = 2; return v; }
ls_bit64 main(){ P r = mk(); r.a = r.a + 10; return r.a; }
