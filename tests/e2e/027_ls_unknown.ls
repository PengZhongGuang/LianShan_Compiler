// 测试：LS_UNKNOWN（默认算真）
// 期望退出码：1

module main;

ls_bit64 main:(){
    or (LS_UNKNOWN) {
        return 1;
    } or (1) {
        return 0;
    };
}
