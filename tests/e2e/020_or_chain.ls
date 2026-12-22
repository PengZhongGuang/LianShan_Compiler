// 测试：or 链（命中第二个）
// 期望退出码：2

module main;

ls_bit64 main:(){
    ls_bit64 x = 2;
    or (x == 1) {
        return 1;
    }
    or (x == 2) {
        return 2;
    }
    or (x == 3) {
        return 3;
    };
    return 0;
}
