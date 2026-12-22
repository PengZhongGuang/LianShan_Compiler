// 契约测试（铁律）：被调函数的实参里不许再调函数（C 语言版 2026-12-07）
// 期望退出码：41（r=6, s=7, u=(1+2)+(3*4)=15, t=6, v=6+7=13 → 6+7+15+13=41）
module main;
open ls_bit64 inc:(ls_bit64)a{ return a + 1; }
open ls_bit64 add:(ls_bit64)a,b:(ls_bit64)b{ return a + b; }
open ls_bit64 main:(){
 ls_bit64 r = inc:5;
 ls_bit64 s = add:3,b:4;
 ls_bit64 u = add:(1+2),b:(3*4);
 ls_bit64 t = inc:5;
 ls_bit64 v = add:t,b:(t + 1);
 return r + s + u + v;
}
