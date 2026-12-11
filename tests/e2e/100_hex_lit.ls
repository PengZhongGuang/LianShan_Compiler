// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/100_hex_lit.ls
// 测试：十六进制字面量
// 期望退出码：42

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 main(){
    ls_bit64 a = 0x2A;       /* 42 */
    ls_bit64 b = 0X2a;       /* 42 */
    or (a == b) {
        return a;
    } or (1) {
        return 0;
    };
}