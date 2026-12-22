// 测试：LS_Env 头文件
// 期望退出码：1

module main;

import ls_env;

extern ls_bit64 ls_arena_init:(ls_bit64)size;

ls_bit64 main:(){
    ls_arena_init:1048576;

    LS_Env *e = ls_env_create:1;
    e.env_id = 42;

    or ((ls_env_is_valid:e) == 1) {
        return 1;
    } or (1) {
        return 0;
    };
}