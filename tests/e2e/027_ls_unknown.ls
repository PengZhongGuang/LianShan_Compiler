// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/027_ls_unknown.ls
// 测试：LS_UNKNOWN（默认算真）
// 期望退出码：1

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 main(){
    or (LS_UNKNOWN) {
        return 1;
    } or (1) {
        return 0;
    };
}
