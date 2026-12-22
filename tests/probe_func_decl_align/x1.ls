module main;
bitGroup P { ls_bit64 a; ls_bit64 b; ls_bit64 c; }
P mk(){ P v; v.a = 1; v.b = 2; v.c = 3; return v; }
ls_bit64 main(){ P r = mk(); return r.c; }
