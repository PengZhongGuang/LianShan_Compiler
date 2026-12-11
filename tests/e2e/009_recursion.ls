// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/009_recursion.ls
// 测试：递归
// 期望退出码：120

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 fact:(ls_bit64)n{
    or (n <= 1) {
        return 1;
    } or (1) {
        return n * fact:n - 1;
    };
}

ls_bit64 main(){
    return fact:5;
}
