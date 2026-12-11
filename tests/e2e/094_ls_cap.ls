// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/094_ls_cap.ls
// 测试：LS_Cap 头文件
// 期望退出码：42

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

import ls_cap;

extern ls_bit64 ls_arena_init:(ls_bit64)size;

ls_bit64 main(){
    ls_arena_init:1048576;

    LS_Cap *c = ls_cap_new(12345, LS_RIGHT_READ + LS_RIGHT_WRITE, 43981);

    or (ls_cap_verify(c) == 1) {
        ls_cap_revoke(c);
        or (ls_cap_verify(c) == 0) {
            return 42;
        } or (1) {
            return 2;
        };
    } or (1) {
        return 1;
    };
}