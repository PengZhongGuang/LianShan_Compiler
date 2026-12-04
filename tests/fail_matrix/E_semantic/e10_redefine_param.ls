// 期望编译失败：error
module t;
ls_bit64 f(ls_bit64 a){ ls_bit64 a = 2; return a; }
ls_bit64 main(){ return f(1); }
