// 测试：整型形参不能传字符串字面量
// 期望编译失败
// 报错：第 1 个参数不能传字符串：f 需要 ls_bit64

module main;

ls_bit64 f:(ls_bit64)x{
    return x;
}

ls_bit64 main:(){
    return f:"hello";
}
