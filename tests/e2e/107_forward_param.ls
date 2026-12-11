// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/107_forward_param.ls
// 测试：前向声明作为参数
// 期望退出码：1

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

bitGroup LS_Env;

ls_bit64 check(LS_Env *e)
// [v3.1 已废弃 EnterMust] 原消息：e cannot be NULL
{
    or (e == 0) { return 0; };
    return 1;
}

ls_bit64 main(){
    /* 传非 0 地址 */
    return check(1);
}