// 契约测试（铁律·反例）：被调函数的实参里调函数 → 必须报错（2026-12-07）
// 期望：编译失败（parse error）
module main;
ls_bit32 funcA:(ls_bit32)a{ ls_bit32 b = a; return b; }
ls_bit32 funcB:(ls_bit32)a{ ls_bit32 b = a; return b; }
ls_bit64 main(){
 ls_bit32 u = funcA:funcB:5;     // 非法：绑定式实参里嵌套
 ls_bit32 v = funcA:(funcB:5);   // 非法：括号实参里嵌套
 ls_bit32 w = funcA:funcB:(5);   // 非法
 return 0;
}
