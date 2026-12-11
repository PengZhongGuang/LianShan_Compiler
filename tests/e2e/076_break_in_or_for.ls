// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/076_break_in_or_for.ls
// 测试：or 链 + loopStop（跳出 for）
// 期望退出码：3

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 main(){
    ls_bit64 sum = 0;
    loop (ls_bit64 i = 0; i < 100; i = i + 1; ;) {
        or (i == 3) {
            loopStop;
        };
        sum = sum + i;
    };
    return sum;
}