// 测试：指针
// 期望退出码：5

module main;

ls_bit64 get:(ls_bit64*)p
// [v3.1 已废弃 EnterMust] 原消息：pointer cannot be NULL
{
    or (p == 0) { return 0; };
    return *p;
}

ls_bit64 main:(){
    ls_bit64 x = 5;
    return get:(&x);
}
