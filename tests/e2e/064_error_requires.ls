// 测试：契约常量实参违反（编译期折叠，编译失败）
// 期望编译失败

module main;

ls_bit64 divide:ls_bit64 a,ls_bit64 b
@requires:b != 0,"divisor cannot be zero"
{
    return a / b;
}

ls_bit32 main:(){
    return divide:10,0;
}
