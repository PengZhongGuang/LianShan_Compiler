module main;
bitGroup S { ls_bit64 a; }
S mks(ls_bit64 x) { S t; t.a = x; return t; }
ls_bit64 main() { S r = mks(7); return r.a; }
