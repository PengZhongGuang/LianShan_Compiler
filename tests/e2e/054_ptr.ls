// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/054_ptr.ls
// 测试：指针
// 期望退出码：5

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 get(ls_bit64 *p)
// [v3.1 已废弃 EnterMust] 原消息：pointer cannot be NULL
{
    or (p == 0) { return 0; };
    return *p;
}

ls_bit64 main(){
    ls_bit64 x = 5;
    return get(&x);
}
