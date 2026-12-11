// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/079_struct_ptr_param.ls
// 测试：结构体指针参数
// 期望退出码：42

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

bitGroup LS_Env {
    ls_bit64 arena;
    ls_bit64 env_id;
}

ls_bit64 get_arena(LS_Env *env)
// [v3.1 已废弃 EnterMust] 原消息：env cannot be NULL
{
    or (env == 0) { return 0; };
    return env.arena;
}

ls_bit64 main(){
    LS_Env e;
    e.arena = 42;
    e.env_id = 7;
    return get_arena(&e);
}