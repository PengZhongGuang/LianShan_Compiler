// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/010_nested_if.ls
// 测试：嵌套 if
// 期望退出码：2

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 main(){
    ls_bit64 x = 7;
    or (x > 5) {
        or (x > 10) {
            return 1;
        } or (1) {
            return 2;
        };
    } or (1) {
        return 3;
    };
}
