// 测试：字符串作为参数
// 期望退出码：7

module main;

ls_bit64 get_len:(ls_bit8*)s{
    return 7;
}

ls_bit64 main:(){
    return get_len:"hello";
}
