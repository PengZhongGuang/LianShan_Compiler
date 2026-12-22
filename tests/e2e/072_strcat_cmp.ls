// 测试：拼接后比较
// 期望退出码：1

module main;

extern ls_bit64 ls_arena_init:(ls_bit64)size;
extern ls_bit64 ls_strcat:(ls_bit8*)a,(ls_bit8*)b;
extern ls_bit64 ls_strcmp:(ls_bit8*)a,(ls_bit8*)b;

ls_bit64 main:(){
    ls_arena_init:4096;
    ls_bit8 *p = ls_strcat:"foo","bar";
    or ((ls_strcmp:p,"foobar") == 0) {
        return 1;
    } or (1) {
        return 0;
    };
}
