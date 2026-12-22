module main;
bitGroup P { ls_bit64 a; ls_bit64 b; }
P mk(){ P v; v.a = 1; v.b = 2; return v; }
ls_bit64 main(){ P r = mk(); ls_bit64 t = r.a + 0; r.a = 9; return t; }
