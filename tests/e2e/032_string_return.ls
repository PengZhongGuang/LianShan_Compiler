// 测试：字符串返回
// 期望退出码：1

module main;

ls_bit64 get_str:(){
    return "world";
}

ls_bit64 main:(){
    ls_bit64 s = get_str:;
    or (s != 0) {
        return 1;
    } or (1) {
        return 0;
    };
}
