// 测试：解引用
// 期望退出码：10

module main;

ls_bit64 main:(){
    ls_bit64 x = 10;
    ls_bit64 *p = &x;
    return *p;
}
