// 测试：ls_strcmp 不等
// 期望退出码：1

module main;

extern ls_bit64 ls_strcmp:(ls_bit8*)a,(ls_bit8*)b;

ls_bit64 main:(){
    or ((ls_strcmp:"abc","abd") != 0) {
        return 1;
    } or (1) {
        return 0;
    };
}
