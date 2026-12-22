module main;
bitGroup P { ls_bit64 a; ls_bit64 b; }
P mk(ls_bit64 x) { P t; t.a = x; t.b = x + 10; return t; }
ls_bit64 main() { P r = mk(1); return r.b; }
