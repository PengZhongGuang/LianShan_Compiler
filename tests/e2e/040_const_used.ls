// 测试：const 作为表达式
// 期望退出码：15

module main;

ls_bit64 main:(){
    const ls_bit64 a = 5;
    const ls_bit64 b = 10;
    return a + b;
}
