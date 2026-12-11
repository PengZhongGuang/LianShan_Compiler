// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/088_import_pub_struct.ls
// 测试：import open struct

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

import geom;

ls_bit64 main(){
    Point p;
    p.x = 3;
    p.y = 4;
    return p.x + p.y;
}