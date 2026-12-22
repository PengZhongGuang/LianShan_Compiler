// 测试：LS_UNKNOWN == LS_TRUE（精确判断，应该假）
// 期望退出码：0

module main;

ls_bit64 main:(){
    or (LS_UNKNOWN == LS_TRUE) {
        return 1;
    } or (1) {
        return 0;
    };
}
