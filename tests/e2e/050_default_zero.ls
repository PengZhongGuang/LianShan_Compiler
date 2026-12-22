// 测试：默认契约（数字 0 编译通过）
// 期望退出码：0

module main;

ls_bit64 divide:(ls_bit64)a,(ls_bit64)b{
    return a / b;
}

ls_bit64 main:(){
    return divide:0,1;
}
