// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/121_contract_call_fail.ls
// 测试：契约嵌套函数失败（返回 0）
// 期望退出码：0

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 is_positive:(ls_bit64)x{
    or (x > 0) {
        return 1;
    } or (1) {
        return 0;
    };
}

ls_bit64 divide(ls_bit64 a, ls_bit64 b)
// [v3.1 已废弃 EnterMust] 原消息：a must be positive
{
    or ((is_positive:a) != 1) { return 0; };
    return a / b;
}

ls_bit64 main(){
    return divide(0, 2);   /* a = 0 → 契约失败 → 返回 0 */
}