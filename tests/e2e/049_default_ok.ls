// 测试：默认契约（数字参数不检查）
// 期望退出码：5

module main;

ls_bit64 divide:(ls_bit64)a,(ls_bit64)b{
    return a / b;
}

ls_bit64 main:(){
    return divide:10,2;
}
