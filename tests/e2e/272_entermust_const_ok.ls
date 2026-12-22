// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/272_entermust_const_ok.ls
// 本用例：REQUIRE: 谓词成立 → 守卫通过，返回函数体的值
// 期望退出码: 1
//
// 语法说明：形参守卫用 REQUIRE: 写在形参类型括号内；REQUIRE 不能放在首参。
//
module main;

ls_bit64 f:(ls_bit64)k,a:(REQUIRE:(a > 0) ls_bit64)a {
    return a;
}

ls_bit64 main:() {
    return f:0,a:1;
}
