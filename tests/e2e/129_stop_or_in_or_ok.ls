// 测试：orNext 在 or 链内（合法）
// 期望退出码：7
module main;

ls_bit64 main:(){
    ls_bit64 x = 1;
    or (x == 1) {
        orNext;       // 命中后继续下一个 or
    }
    or (x == 2) {
        return 42;
    };
    or (x == 1) {
        return 7;      // ← 如果 orNext 工作，这里执行
    };
    return 0;
}