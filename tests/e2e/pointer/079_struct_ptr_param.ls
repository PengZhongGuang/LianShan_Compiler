// 测试：结构体指针参数
// 期望退出码：42

module main;

bitGroup LS_Env {
    ls_bit64 arena;
    ls_bit64 env_id;
}

ls_bit64 get_arena:(LS_Env*)env
// [v3.1 已废弃 EnterMust] 原消息：env cannot be NULL
{
    or (env == 0) { return 0; };
    return env.arena;
}

ls_bit64 main:(){
    LS_Env e;
    e.arena = 42;
    e.env_id = 7;
    return get_arena:(&e);
}