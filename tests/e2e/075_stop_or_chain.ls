// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/075_stop_or_chain.ls
// 测试：or 链 + orNext（只停 or 链，for 继续）
// 期望退出码：6

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 main(){
    ls_bit64 sum = 0;
    loop (ls_bit64 i = 0; i < 9; i = i + 1; ;) {
        sum = sum + 1;
        or (i == 5) {
            or (i == 5) {
                or (i == 5) {
                    loopStop;
                };
            };
        };
    };
    return sum;
}