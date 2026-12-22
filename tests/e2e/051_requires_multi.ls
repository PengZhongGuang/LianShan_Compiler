// 测试：多个 @EnterMust
// 期望退出码：5

module main;

ls_bit64 divide:(ls_bit64)a,(ls_bit64)b
// [v3.1 已废弃 EnterMust] 原消息：divisor cannot be zero
// [v3.1 已废弃 EnterMust] 原消息：divisor cannot be zero
// [v3.1 已废弃 EnterMust] 原消息：dividend must be positive
{
    or (b == 0) { return 0; };
    or (a <= 0) { return 0; };
    return a / b;
}

ls_bit64 main:(){
    return divide:10,2;
}
