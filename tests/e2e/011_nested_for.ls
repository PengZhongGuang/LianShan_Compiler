// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/011_nested_for.ls
// 测试：嵌套 for
// 期望退出码：9

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 main(){
    ls_bit64 total = 0;
    loop (ls_bit64 i = 0; i < 3; i = i + 1; ;) {
        loop (ls_bit64 j = 0; j < 3; j = j + 1; ;) {
            total = total + 1;
        };
    };
    return total;
}
