// 测试：enum
// 期望退出码：42

module main;

bitSort Color {
    RED   = 0,
    GREEN = 1,
    BLUE  = 42
}

ls_bit64 main:(){
    return BLUE;
}