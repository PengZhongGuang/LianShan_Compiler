// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/124_param_mutate_err.ls
// 测试：非指针非 struct 参数禁止赋值（规则 4）
// 期望编译失败

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 bad:(ls_bit64)a{
    a = 10;   /* 应该报错：a 是数字参数 */
    return a;
}

ls_bit64 main(){
    return bad:5;
}