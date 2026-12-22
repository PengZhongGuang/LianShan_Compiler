// 测试：ENSURE: 条件在编译期可折叠且为假 → 编译报错
// 期望编译失败

module main;

ENSURE:(5 == 100) ls_bit64 wrong:()
{
    return 0;
}

ls_bit64 main:(){
    return wrong:;
}
