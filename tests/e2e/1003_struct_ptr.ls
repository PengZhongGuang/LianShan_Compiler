// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/1003_struct_ptr.ls
// 期望退出码：14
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
    Point *pp = &p;          // pp 指向 p 的数据块
    pp.x = 10;               // 通过指针改字段（连山语法：pp.x）
    return pp.x + pp.y;      // 10 + 4 = 14
}