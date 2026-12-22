module main;
bitGroup P { ls_bit64 x; ls_bit64 y; }
P mk(ls_bit64 a){ P v; v.x = a; v.y = a + 1; return v; }
ls_bit64 main(){ P r = mk(1); or (r.x == 1) { return 5; } or (1) { } ; return 0; }
