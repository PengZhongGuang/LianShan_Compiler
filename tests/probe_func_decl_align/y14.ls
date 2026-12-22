module main;
bitGroup P { ls_bit64 a; ls_bit64 b; }
P mk(){ P v; v.a = 1; v.b = 2; return v; }
ls_bit64 main(){ ls_bit64 n = 1; P r = mk(); return r.b; }
