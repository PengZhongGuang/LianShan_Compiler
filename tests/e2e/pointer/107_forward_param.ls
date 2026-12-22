// 测试：前向声明作为参数
// 期望退出码：1

module main;

bitGroup LS_Env;

ls_bit64 check:(LS_Env*)e
// [v3.1 已废弃 EnterMust] 原消息：e cannot be NULL
{
    or (e == 0) { return 0; };
    return 1;
}

ls_bit64 main:(){
    /* 传非 0 地址 */
    return check:1;
}