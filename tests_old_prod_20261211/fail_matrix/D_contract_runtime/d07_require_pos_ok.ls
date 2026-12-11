// 期望退出码：12
module t;
ls_bit64 add(ls_bit64 a, REQUIRE:(a > 0) ls_bit64 b){ return a + b; }
ls_bit64 main(){ return add(7, 5); }
