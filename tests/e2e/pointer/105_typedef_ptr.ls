// 测试：typedef 指针别名
// 期望退出码：10

module main;

bitNickName ls_bit64 *int_ptr;

ls_bit64 main:(){
    ls_bit64 x = 10;
    int_ptr p= &x;
    return *p;
}