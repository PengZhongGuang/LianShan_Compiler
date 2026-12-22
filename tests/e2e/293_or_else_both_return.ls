// 测试：or/of 两支都 return → 无警告，控制流齐全
// 期望退出码：2

module main;

ls_bit64 f:(ls_bit64)x {
    or (x == 1) {
        return 1;
    } or (1) {
        return 2;
    };
}

ls_bit64 main:(){
    return f:0;
}
