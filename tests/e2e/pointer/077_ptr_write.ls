// 测试：指针写（*p = 10 改 x）
// 期望退出码：10

module main;

ls_bit64 main:(){
    ls_bit64 x = 5;
    ls_bit64 *p = &x;
    *p = 10;
    return x;
}