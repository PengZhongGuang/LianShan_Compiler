// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/272_entermust_const_ok.ls
// 本用例：ENSURE: 谓词成立 → 守卫通过，返回函数体的值
// 期望退出码: 1
//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ENSURE:(a > 0) ls_bit64 f(ls_bit64 a) {
    return a;
}

ls_bit64 main() {
    return f(1);
}
