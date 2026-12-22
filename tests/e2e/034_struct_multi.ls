// 测试：多个结构体变量
// 期望退出码：35

module main;

bitGroup Point {
    ls_bit64 x;
    ls_bit64 y;
}

ls_bit64 main:(){
    Point p;
    Point q;
    p.x = 10;
    p.y = 20;
    q.x = 5;
    q.y = 25;
    return p.x + q.y;
}
