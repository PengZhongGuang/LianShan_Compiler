// 测试：逻辑或 || 全假
// 期望退出码：0

module main;

ls_bit64 main:(){
    ls_bit64 a = 0;
    ls_bit64 b = 0;
    or (a || b) {
        return 1;
    } or (1) {
        return 0;
    };
}
