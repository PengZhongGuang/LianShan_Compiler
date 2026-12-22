// 测试：非指针非 struct 参数禁止赋值（规则 4）
// 期望编译失败

module main;

ls_bit64 bad:(ls_bit64)a{
    a = 10;   /* 应该报错：a 是数字参数 */
    return a;
}

ls_bit64 main:(){
    return bad:5;
}