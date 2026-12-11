// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/056_import.ls
// 测试：模块导入（open 符号可见）
// 期望退出码：7

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

import io;

ls_bit64 main(){
    return add(3, 4);
}
