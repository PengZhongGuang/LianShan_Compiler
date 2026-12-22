// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/009_recursion.ls
// 测试：递归
// 期望退出码：120
//
// 语法说明：函数调用自身参与运算需加 `()`，实参表达式用括号包裹：fact:(n - 1)。
//
module main;

ls_bit64 fact:(ls_bit64)n{
    or (n <= 1) {
        return 1;
    } or (1) {
        return n * fact:(n - 1);
    };
}

ls_bit64 main:(){
    return fact:5;
}
