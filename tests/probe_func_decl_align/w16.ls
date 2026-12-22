module m;
ls_bit64 f(ls_bit64 x){
  or (x == 0) { return 100; }
  loop (ls_bit64 i = 0; i < 0; i++; ;) { };
  return x + 1;
}
ls_bit64 main(){ return f(0); }
