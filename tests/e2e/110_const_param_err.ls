// 测试：const 参数不可赋值
// 期望编译失败

module main;

fn bad:const ls_bit64 x{
    x = 10;   /* 应该报错 */
    return x;
}

ls_bit64 main:(){
    return bad:5;
}