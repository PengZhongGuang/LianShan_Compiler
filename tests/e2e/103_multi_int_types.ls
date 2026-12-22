// 测试：多整数类型（语法接受）
// 期望退出码：42

module main;

ls_bit64 main:(){
    ls_bit8 a= 42;
    ls_bit16 b= 42;
    ls_bit32 c= 42;
    ls_bit64 d= 42;
    return a + b + c + d - 126;
}