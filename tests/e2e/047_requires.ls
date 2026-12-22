// 测试：显式 @EnterMust 通过
// 期望退出码：5

module main;

ls_bit64 divide:(ls_bit64)a,(ls_bit64)b
// [v3.1 已废弃 EnterMust] 原消息：divisor cannot be zero
{
    or (b == 0) { return 0; };
    return a / b;
}

ls_bit64 main:(){
    return divide:10,2;
}
