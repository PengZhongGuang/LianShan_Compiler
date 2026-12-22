// 测试：const 参数
// 期望退出码：1

module main;

ls_bit64 check:(ls_bit64)x
// [v3.1 已废弃 EnterMust] 原消息：x must be 42
{
    or (x != 42) { return 0; };
    return 1;
}

ls_bit64 main:(){
    return check:42;
}