// KNOWN_ISSUE // 期望退出码：1
module t;
ENSURE:(r >= 0) ls_bit64 f(ls_bit64 a){ ls_bit64 r = 0 - a; return r; }
ls_bit64 main(){ return f(10); }
