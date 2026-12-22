module main;
open ls_bit64 pub(ls_bit64 x) { return x + 1; }
ls_bit64 priv(ls_bit64 x) { return x + 2; }
ls_bit64 main() { return priv(pub(1)); }
