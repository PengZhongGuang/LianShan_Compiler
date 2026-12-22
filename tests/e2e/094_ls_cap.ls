// 测试：LS_Cap 头文件
// 期望退出码：42

module main;

import ls_cap;

extern ls_bit64 ls_arena_init:(ls_bit64)size;

ls_bit64 main:(){
    ls_arena_init:1048576;

    LS_Cap *c = ls_cap_new:12345,(LS_RIGHT_READ + LS_RIGHT_WRITE),43981;

    or ((ls_cap_verify:c) == 1) {
        ls_cap_revoke:c;
        or ((ls_cap_verify:c) == 0) {
            return 42;
        } or (1) {
            return 2;
        };
    } or (1) {
        return 1;
    };
}