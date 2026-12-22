// 测试：嵌套 if
// 期望退出码：2

module main;

ls_bit64 main:(){
    ls_bit64 x = 7;
    or (x > 5) {
        or (x > 10) {
            return 1;
        } or (1) {
            return 2;
        };
    } or (1) {
        return 3;
    };
}
