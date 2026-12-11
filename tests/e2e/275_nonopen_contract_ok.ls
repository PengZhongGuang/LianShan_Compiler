// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/275_nonopen_contract_ok.ls
// 本用例：非 open 函数写 ENSURE: → 允许，照常检查
// 期望退出码: 7（f(1) 返回 1，+6）
//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ENSURE:(a > 0) ls_bit64 f(ls_bit64 a) {
    return a;
}

ls_bit64 main() {
    return f(1) + 6;
}
