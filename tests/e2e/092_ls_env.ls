// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/092_ls_env.ls
// 测试：LS_Env 头文件
// 期望退出码：1

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

import ls_env;

extern ls_bit64 ls_arena_init:(ls_bit64)size;

ls_bit64 main(){
    ls_arena_init:1048576;

    LS_Env *e = ls_env_create(1);
    e.env_id = 42;

    or (ls_env_is_valid(e) == 1) {
        return 1;
    } or (1) {
        return 0;
    };
}