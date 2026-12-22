// 测试：结构体实体参数的自动 NULL 契约（规则 2）
// 期望退出码：7

module main;

bitGroup Point {
    ls_bit64 x;
    ls_bit64 y;
}

ls_bit64 sum_point:(Point)p{
    return p.x + p.y;
}

ls_bit64 main:(){
    Point p;
    p.x = 3;
    p.y = 4;
    return sum_point:p;   /* 传结构体实体，地址非空 → 通过，但是消耗了很多时间，说明编译逻辑有问题，需要进一步排查 */
}