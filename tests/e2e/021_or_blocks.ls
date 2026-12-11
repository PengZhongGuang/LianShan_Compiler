// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/021_or_blocks.ls
// 测试：独立 or 块（互不跳过）
// 期望退出码：3

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 main(){
    ls_bit64 x = 1;
    ls_bit64 result = 0;
    or (x == 1) {
        result = 1;
    };
    or (x == 2) {
        result = 2;
    };
    or (x == 1) {
        result = 3;
    };
    return result;
}
