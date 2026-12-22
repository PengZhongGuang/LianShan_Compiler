// 测试：显式 @requires 常量实参违反（编译期折叠，编译失败）
// 期望编译失败

module main;

fn (divide:ls_bit64 a,ls_bit64 b) -> ls_bit64
@requires:b != 0,"divisor cannot be zero"
{
    return a / b;
}

ls_bit64 main:(){
    return divide:10,0;
}
