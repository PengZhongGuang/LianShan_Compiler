// 期望退出码：5
module t;
ls_bit64 div:(ls_bit64)a,b:(REQUIRE:(b != 0) ls_bit64)b){ return a / b; }
ls_bit64 main(){ return div:10,b:2; }
