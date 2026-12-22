// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/052_ensures.ls
// 测试：REQUIRE: 传参契约（b != 0）+ ENSURE: 返回契约守卫通过
// 期望退出码：5（a/b = 5，且调用时 b != 0 成立）
//
// 语法说明：ENSURE 只校验返回值（管不到形参）；形参守卫用 REQUIRE:
//           写在形参类型括号内：b:(REQUIRE:(cond) 类型)b
//
module main;

ENSURE:(1) ls_bit64 divide:(ls_bit64)a,b:(REQUIRE:(b != 0) ls_bit64)b{
    return a / b;
}

ls_bit64 main:(){
    return divide:10,b:2;
}
