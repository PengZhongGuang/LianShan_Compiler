// 测试：LS_UNKNOWN == LS_UNKNOWN（精确判断）
// 期望退出码：1

module main;

ls_bit64 main:(){
    or (LS_UNKNOWN == LS_UNKNOWN) {
        return 1;
    } or (1) {
        return 0;
    };
}
