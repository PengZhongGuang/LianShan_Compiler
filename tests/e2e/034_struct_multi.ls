// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/034_struct_multi.ls
// 测试：多个结构体变量
// 期望退出码：35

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
    Point q;
    p.x = 10;
    p.y = 20;
    q.x = 5;
    q.y = 25;
    return p.x + q.y;
}
