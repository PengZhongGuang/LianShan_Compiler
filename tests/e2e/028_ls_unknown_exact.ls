// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/028_ls_unknown_exact.ls
// 测试：LS_UNKNOWN == LS_UNKNOWN（精确判断）
// 期望退出码：1

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 main(){
    or (LS_UNKNOWN == LS_UNKNOWN) {
        return 1;
    } or (1) {
        return 0;
    };
}
