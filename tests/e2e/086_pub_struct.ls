// 测试：open struct
// 期望退出码：7

module main;

bitGroup Point {
    ls_bit64 x;
    ls_bit64 y;
}

ls_bit64 main:(){
    Point p;
    p.x = 3;
    p.y = 4;
    return p.x + p.y;
}