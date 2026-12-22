// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/275_nonopen_contract_ok.ls
// 本用例：非 open 函数写 REQUIRE: 形参契约 → 允许，照常检查
// 期望退出码: 7（f 返回 1，+6）
//
// 语法说明：形参守卫用 REQUIRE: 写在形参类型括号内；REQUIRE 不能放在首参。
//
module main;

ls_bit64 f:(ls_bit64)k,a:(REQUIRE:(a > 0) ls_bit64)a {
    return a;
}

ls_bit64 main:() {
    ls_bit64 r = f:0,a:1;
    return r + 6;
}
