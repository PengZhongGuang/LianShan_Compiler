// 测试：逻辑与 &&
// 期望退出码：1

module main;

ls_bit64 main:(){
    ls_bit64 a = 1;
    ls_bit64 b = 1;
    or (a && b) {
        return 1;
    } or (1) {
        return 0;
    };
}
