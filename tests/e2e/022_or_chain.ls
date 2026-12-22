// 测试：or 链
// 期望退出码：1

module main;

ls_bit64 main:(){
    ls_bit64 x = 1;
    ls_bit64 result = 0;
    or (x < 2) {
        result += 1;
    }
    or (x < 3) {
        result += 1;
    }
    or (x < 4) {
        result += 1;
    };
    return result;
}
