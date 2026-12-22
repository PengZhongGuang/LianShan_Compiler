// 测试：逻辑链 a && b || c
// 期望退出码：1

module main;

ls_bit64 main:(){
    ls_bit64 a = 1;
    ls_bit64 b = 0;
    ls_bit64 c = 1;
    or (a && b || c) {
        return 1;
    } or (1) {
        return 0;
    };
}
