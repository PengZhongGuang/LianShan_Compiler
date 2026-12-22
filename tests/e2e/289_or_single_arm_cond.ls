// 测试：单臂 or 链的条件真的生效（曾整条被丢弃）
// 期望退出码：21

module main;

ls_bit64 f:(ls_bit64)x {
    or (x == 1) {
        return 10;
    };
    return 20;
}

ls_bit64 main:(){
    return (f:1) + (f:2) + (f:3) - 29;
}
