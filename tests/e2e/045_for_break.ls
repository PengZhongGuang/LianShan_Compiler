// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/045_for_break.ls
// 测试：for 里 loopStop
// 期望退出码：10

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 main(){
    ls_bit64 sum = 0;
    loop (ls_bit64 i = 0; i < 100; i = i + 1; ;) {
        or (i >= 5) {
            loopStop;
        };
        sum = sum + i;
    };
    return sum;   // 0+1+2+3+4 = 10
}
