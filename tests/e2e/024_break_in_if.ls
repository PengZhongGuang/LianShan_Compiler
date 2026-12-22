// 测试：orNext 在 if 里跳出 or 链
// 期望退出码：2

module main;

ls_bit64 main:(){
    ls_bit64 x = 0;
    ls_bit64 result = 0;
    or (x < 1) {
        result += 1;
        orNext;
    }
    or (x < 2) {
        result += 1;
    }
    or (x < 3) {
        result += 1;
    }
    or (x < 4) {
        result += 1;
    }
    or (x < 5) {
        result += 1;
    }
    or (x < 6) {
        result += 1;
    };
    return result;
}
