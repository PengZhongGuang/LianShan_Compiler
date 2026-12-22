// tests/e2e/array/131_struct_multi_array.ls
// 测试：struct 字段多维数组
// 期望退出码：60

module main;

bitGroup Matrix {
    ls_bit64 cells[2][3];
}

ls_bit64 main:(){
    Matrix m;
    m.cells[0][0] = 10;
    m.cells[0][1] = 20;
    m.cells[1][2] = 30;
    return m.cells[0][0] + m.cells[0][1] + m.cells[1][2];
}