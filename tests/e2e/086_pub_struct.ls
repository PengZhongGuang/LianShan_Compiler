// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/086_pub_struct.ls
// 测试：open struct
// 期望退出码：7

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

bitGroup Point {
    ls_bit64 x;
    ls_bit64 y;
}

ls_bit64 main(){
    Point p;
    p.x = 3;
    p.y = 4;
    return p.x + p.y;
}