// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/089_ls_result_header.ls
// 测试：import ls_result 头文件
// 期望退出码：42

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

import ls_result;

extern ls_bit64 ls_arena_init:(ls_bit64)size;
extern ls_bit64 ls_alloc:(ls_bit64)n;

LS_Result *make_ok(ls_bit64 v)
{
    LS_Result *r = ls_alloc:16;
    r.code = LS_OK;
    r.value = v;
    return r;
}

LS_Result *make_err(ls_bit64 c)
{
    LS_Result *r = ls_alloc:16;
    r.code = c;
    r.value = 0;
    return r;
}

ls_bit64 main(){
    ls_arena_init:1048576;

    LS_Result *r = make_ok(42);
    or (r.code != LS_OK) {
        return 1;
    } or (1) {
        LS_Result *e = make_err(LS_ERR_OOM);
        or (e.code == LS_ERR_OOM) {
            return r.value;
        } or (1) {
            return 2;
        };
    };
}