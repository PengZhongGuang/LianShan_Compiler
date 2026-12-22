module m;
ls_bit64 f(ls_bit64 x){
  or (x == 0) {
    return 100;
  }
  or (1) {
    ls_bit64 y = 2;
    return y;
  }
  ;
}
ls_bit64 main(){ return f(1); }
