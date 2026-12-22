// 测试：ls_char_at
// 期望退出码：97

module main;

extern ls_bit64 ls_char_at:(ls_bit8*)s,(ls_bit64)i;

ls_bit64 main:(){
    return ls_char_at:"abc",0;
}
