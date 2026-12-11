// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/029_ls_unknown_vs_true.ls
// 测试：LS_UNKNOWN == LS_TRUE（精确判断，应该假）
// 期望退出码：0

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 main(){
    or (LS_UNKNOWN == LS_TRUE) {
        return 1;
    } or (1) {
        return 0;
    };
}
