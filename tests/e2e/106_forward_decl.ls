// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/106_forward_decl.ls
// 测试：前向声明
// 期望退出码：42

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

bitGroup LS_Env;
bitGroup LS_Arena;

ls_bit64 main(){
    /* 前向声明的结构体可以用作指针类型 */
    LS_Env *e = 0;
    LS_Arena *a = 0;

    or (e == 0) {
        or (a == 0) {
            return 42;
        } or (1) {
            return 2;
        };
    } or (1) {
        return 1;
    };
}