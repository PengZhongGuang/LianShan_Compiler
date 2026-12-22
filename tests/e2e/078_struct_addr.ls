// 测试：结构体字段连续
// 期望退出码：1

module main;

bitGroup Point {
    ls_bit64 x;
    ls_bit64 y;
}

ls_bit64 main:(){
    Point p;
    p.x = 100;
    p.y = 200;
    ls_bit64 q = p.x + p.y;
    or (q == 300) {
        return 1;
    } or (1) {
        return 0;
    };
}