// 测试：多维数组
// 期望退出码：42

module main;

ls_bit64 main:(){
    ls_bit64 m[3][4];

    m[1][2] = 42;

    return m[1][2];
}