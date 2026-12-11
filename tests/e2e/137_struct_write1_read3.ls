// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/137_struct_write1_read3.ls
//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

bitGroup Point {
    ls_bit64 coords[3];
}

ls_bit64 main(){
    Point p;
    p.coords[0] = 10;
    p.coords[1] = 20;
    p.coords[2] = 30;
    return p.coords[0] + p.coords[1] + p.coords[2];
}