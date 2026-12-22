// 测试：import open struct（跨模块可见的 open 结构体）
// 期望退出码：7

module main;

import geom;

ls_bit64 main:(){
    Point p;
    p.x = 3;
    p.y = 4;
    return p.x + p.y;
}
