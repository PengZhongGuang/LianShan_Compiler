// 测试：结构体指针字段写
// 期望退出码：100

module main;

bitGroup Pair {
    ls_bit64 a;
    ls_bit64 b;
}

ls_bit64 set_a:(Pair*)p,(ls_bit64)v
// [v3.1 已废弃 EnterMust] 原消息：p cannot be NULL
{
    or (p == 0) { return 0; };
    p.a = v;
    return 0;
}

ls_bit64 main:(){
    Pair x;
    set_a:(&x),100;
    return x.a;
}