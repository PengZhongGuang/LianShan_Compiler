// 测试：LS_TRUE
// 期望退出码：1

module main;

ls_bit64 main:(){
    or (LS_TRUE) {
        return 1;
    } or (1) {
        return 0;
    };
}
