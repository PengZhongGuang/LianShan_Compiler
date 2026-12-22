module main;
bitGroup P { ls_bit64 a; ls_bit64 b; }
ls_bit64 id(ls_bit64 n){ return n; }
ls_bit64 main(){ P r; r.a = id(7); return r.a; }
