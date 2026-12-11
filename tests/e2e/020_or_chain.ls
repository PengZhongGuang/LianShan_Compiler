// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/020_or_chain.ls
// 测试：or 链（命中第二个）
// 期望退出码：2

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 main(){
    ls_bit64 x = 2;
    or (x == 1) {
        return 1;
    }
    or (x == 2) {
        return 2;
    }
    or (x == 3) {
        return 3;
    };
    return 0;
}
