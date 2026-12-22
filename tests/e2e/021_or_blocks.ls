// 测试：独立 or 块（互不跳过）
// 期望退出码：3

module main;

ls_bit64 main:(){
    ls_bit64 x = 1;
    ls_bit64 result = 0;
    or (x == 1) {
        result = 1;
    };
    or (x == 2) {
        result = 2;
    };
    or (x == 1) {
        result = 3;
    };
    return result;
}
