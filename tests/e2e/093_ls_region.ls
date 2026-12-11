// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/093_ls_region.ls
// 测试：LS_Region 头文件
// 期望退出码：100

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

import ls_region;

extern ls_bit64 ls_arena_init:(ls_bit64)size;

ls_bit64 main(){
    ls_arena_init:1048576;

    ls_bit64 a_ = ls_alloc(64);

    LS_Region *r = ls_region_create(a_, 64);

    ls_bit64 a = ls_region_alloc(r, 8);
    ls_bit64 b = ls_region_alloc(r, 8);
    ls_bit64 c = ls_region_alloc(r, 8);

    or (b == a + 8) {
        or (c == a + 16) {
            return 100;
        } or (1) {
            return 2;
        };
    } or (1) {
        return 1;
    };
}