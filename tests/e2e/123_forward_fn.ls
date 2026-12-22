// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/123_forward_fn.ls
// 测试：函数前向声明（互递归）
// 期望退出码：1
//
// 语法说明：函数调用自身参与运算需加 `()`，实参表达式用括号包裹：is_odd:(n - 1)。
//
module main;

ls_bit64 is_even:(ls_bit64)n;
ls_bit64 is_odd:(ls_bit64)n;

ls_bit64 is_even:(ls_bit64)n{
    or (n == 0) {
        return 1;
    } or (1) {
        return is_odd:(n - 1);
    };
}

ls_bit64 is_odd:(ls_bit64)n{
    or (n == 0) {
        return 0;
    } or (1) {
        return is_even:(n - 1);
    };
}

ls_bit64 main:(){
    return is_even:10;   // 10 是偶数 → 1
}
