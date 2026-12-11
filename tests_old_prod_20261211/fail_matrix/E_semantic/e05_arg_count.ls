// 期望编译失败：error
module t;
ls_bit64 f(ls_bit64 a){ return a; }
ls_bit64 main(){ return f(1, 2, 3); }
