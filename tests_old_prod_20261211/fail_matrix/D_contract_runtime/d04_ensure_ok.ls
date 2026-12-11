// 期望退出码：5
// ENSURE 返回值变量：编译器自动建 r；`r = 5`，r - a = 5 - 0？不，直接返回 r
module t;
ENSURE:(r >= 0) ls_bit64 f(ls_bit64 a){ r = 5; return r; }
ls_bit64 chk(ls_bit64 z){ return f(z); }
ls_bit64 main(){ return chk(3); }
