// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/090_contract_proof.ls
// 测试：ENSURE: 返回契约守卫通过
// 期望退出码：5（a/b = 5，且 b != 0 成立）

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ENSURE:(b != 0 && a / b > 0) ls_bit64 divide(ls_bit64 a, ls_bit64 b)
{
    or (b == 0) { return 0; };
    return a / b;
}

ls_bit64 main(){
    return divide(10, 2);
}
