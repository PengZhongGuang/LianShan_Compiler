// 测试：const 不可赋值（应该编译失败）
// 期望编译失败

module main;

ls_bit64 main:(){
    const ls_bit64 x = 5;
    x = 10;
    return x;
}
