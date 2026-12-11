// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/018_logical_or_false.ls
// 测试：逻辑或 || 全假
// 期望退出码：0

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 main(){
    ls_bit64 a = 0;
    ls_bit64 b = 0;
    or (a || b) {
        return 1;
    } or (1) {
        return 0;
    };
}
