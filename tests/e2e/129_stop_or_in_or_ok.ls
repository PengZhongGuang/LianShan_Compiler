// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/129_stop_or_in_or_ok.ls
// 测试：orNext 在 or 链内（合法）
// 期望退出码：7
//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 main(){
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