// 测试：比较运算
// 期望退出码：1

module main;

ls_bit64 main:(){
    ls_bit64 x = 5;
    or (x == 5) {
        return 1;
    } or (1) {
        return 0;
    };
}
