// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/057_import_private.ls
// 测试：模块私有函数不可见

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

import io;

ls_bit64 main(){
    return helper();
}
