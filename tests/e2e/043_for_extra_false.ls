// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/043_for_extra_false.ls
// 测试：for extra 为假（先判断后执行）
// 期望退出码：45

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 main(){
    ls_bit64 sum = 0;
    loop (ls_bit64 i = 0; i < 10; i = i + 1; 0;) {
        sum = sum + i;
    };
    return sum;
}
