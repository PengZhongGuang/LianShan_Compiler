// 测试：浮点比较
// 期望退出码：42

module main;

ls_bit64 main:(){
    ls_bit1_bit11_bit52 a= 3.14;
    ls_bit1_bit11_bit52 b= 1.5;
    or (a > b) {
        or (a != b) {
            return 42;
        } or (1) {
            return 1;
        };
    } or (1) {
        return 0;
    };
}