// 期望退出码：1
// ENSURE 返回值变量：编译器自动建 r（前提示声明，直接赋值）；
// 违约（r < 0）→ 守卫打印 contract violation 并 exit(1)
module t;
ENSURE:(r >= 0) ls_bit64 f(ls_bit64 a){ r = 0 - 10; return r + a; }
ls_bit64 main(){ return f(10); }
