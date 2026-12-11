// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/131_struct_multi_array.ls
// 测试：struct 字段多维数组
// 期望退出码：60

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

bitGroup Matrix {
    ls_bit64 cells[2][3];
}

ls_bit64 main(){
    Matrix m;
    m.cells[0][0] = 10;
    m.cells[0][1] = 20;
    m.cells[1][2] = 30;
    return m.cells[0][0] + m.cells[0][1] + m.cells[1][2];
}