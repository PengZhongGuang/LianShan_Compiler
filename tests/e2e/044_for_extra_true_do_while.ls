// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/044_for_extra_true_do_while.ls
// 测试：for extra 为真，先执行一次（do-while）
// 期望退出码：10

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 main(){
    ls_bit64 i = 10;
    ls_bit64 sum = 0;
    loop (; i < 10; i = i + 1; 1;) {
        sum = sum + 10;   // 先执行一次，即使 cond 假
    };
    return sum;
}
