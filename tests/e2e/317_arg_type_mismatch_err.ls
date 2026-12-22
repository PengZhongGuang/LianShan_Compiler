// 测试：参数类型不匹配（整型形参收到指针）
// 期望编译失败
// 报错：第 1 个参数类型不匹配：需要 ls_bit64，传入 ls_bit64*

module main;

ls_bit64 f:(ls_bit64)x{
    return x;
}

ls_bit64 main:(){
    ls_bit64 a = 5;
    ls_bit64 *p = &a;
    return f:p;
}
