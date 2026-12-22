// 测试：字符串拼接
// 期望退出码：11

module main;

extern ls_bit64 ls_arena_init:(ls_bit64)size;
extern ls_bit64 ls_strcat:(ls_bit8*)a,(ls_bit8*)b;
extern ls_bit64 ls_strlen:(ls_bit8*)s;

ls_bit64 main:(){
    ls_arena_init:4096;
    ls_bit8 *p = ls_strcat:"hello"," world";
    return ls_strlen:p;
}
