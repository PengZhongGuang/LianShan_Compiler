// 测试：ls_strlen
// 期望退出码：5

module main;

extern ls_bit64 ls_strlen:(ls_bit8*)s;

ls_bit64 main:(){
    return ls_strlen:"hello";
}
