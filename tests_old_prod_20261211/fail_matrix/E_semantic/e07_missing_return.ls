// 期望编译失败：error
module t;
ls_bit64 f(ls_bit64 a){ or (a > 0) { return 1; } }
ls_bit64 main(){ return f(1); }
