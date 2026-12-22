// 测试：契约常量折叠（规则 5，调用点常量违反 @guard）
// 期望编译失败

module main;

ls_bit64 divide:ls_bit64 a,ls_bit64 b
@guard:b != 0,"divisor cannot be zero"
{
    return a / b;
}

ls_bit64 main:(){
    return divide:10,0;   /* 编译期应报错：b 是常量 0 */
}