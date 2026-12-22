// 测试：LS_FALSE
// 期望退出码：0

module main;

ls_bit64 main:(){
    or (LS_FALSE) {
        return 1;
    } or (1) {
        return 0;
    };
}
