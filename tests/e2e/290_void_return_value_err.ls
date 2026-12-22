// 测试：ls_void 函数里 return 值必须报编译错误
// 期望编译失败

module main;

ls_void f:(ls_bit64)x {
    return x;
}

ls_bit64 main:(){
    f:1;
    return 0;
}
