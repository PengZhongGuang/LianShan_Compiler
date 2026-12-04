// KNOWN_ISSUE // 期望退出码：5
module t;
ENSURE:(r >= 0) ls_bit64 f(ls_bit64 a){ ls_bit64 r = a; return r; }
ls_bit64 main(){ return f(5); }
