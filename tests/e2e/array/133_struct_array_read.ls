// tests/e2e/array/133_struct_array_read.ls
// 测试：bitGroup字段数组
// 期望退出码：10
module main;

bitGroup Point {
    ls_bit64 coords[3];
}

ls_bit64 main:(){
    Point p;
    p.coords[0] = 10;
    return p.coords[0];
}