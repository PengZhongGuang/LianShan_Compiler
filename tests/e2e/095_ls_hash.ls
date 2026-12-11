// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/095_ls_hash.ls
// 测试：LS_Hash 头文件
// 期望退出码：1

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

import ls_hash;

ls_bit64 main(){
    ls_bit64 h1 = ls_hash_l1("abc", 3);
    ls_bit64 h2 = ls_hash_l2("abc", 3);

    or (h1 != 0) {
        or (h2 != 0) {
            return 1;
        } or (1) {
            return 2;
        };
    } or (1) {
        return 1;
    };
}