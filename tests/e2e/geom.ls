// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/geom.ls
//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module geom;

bitGroup Point {
    ls_bit64 x;
    ls_bit64 y;
}