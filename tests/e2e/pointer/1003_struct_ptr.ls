// tests/e2e/1003_struct_ptr.ls
// 期望退出码：14
module main;

bitGroup Point {
    ls_bit64 x;
    ls_bit64 y;
}

ls_bit64 main:(){
    Point p;
    p.x = 3;
    p.y = 4;
    Point *pp = &p;          // pp 指向 p 的数据块
    pp.x = 10;               // 通过指针改字段（连山语法：pp.x）
    return pp.x + pp.y;      // 10 + 4 = 14
}