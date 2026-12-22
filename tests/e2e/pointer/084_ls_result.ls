// 测试：ls_result（结构体指针返回）
// 期望退出码：42

module main;

extern ls_bit64 ls_print_str:(ls_bit64)buf,(ls_bit64)len;
extern ls_bit64 ls_print_int:(ls_bit64)x;
extern ls_bit64 ls_print_ln:();
extern ls_bit64 ls_arena_init:(ls_bit64)size;
extern ls_bit64 ls_alloc:(ls_bit64)n;

bitGroup LS_Result {
    ls_bit64 code;
    ls_bit64 value;
}

LS_Result * make_result:(ls_bit64)c,(ls_bit64)v
// [v3.1 已废弃 EnterMust] 原消息：always true
{
    LS_Result *r = ls_alloc:16;
    r.code = c;
    r.value = v;
    return r;
}

ls_bit64 main:(){
    ls_arena_init:1048576;
    LS_Result *r = make_result:0,42;
    return r.value;
}