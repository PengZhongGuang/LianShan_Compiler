// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/080_struct_ptr_field.ls
// 测试：结构体指针字段写
// 期望退出码：100

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

bitGroup Pair {
    ls_bit64 a;
    ls_bit64 b;
}

ls_bit64 set_a(Pair *p,ls_bit64 v)
// [v3.1 已废弃 EnterMust] 原消息：p cannot be NULL
{
    or (p == 0) { return 0; };
    p.a = v;
    return 0;
}

ls_bit64 main(){
    Pair x;
    set_a(&x, 100);
    return x.a;
}