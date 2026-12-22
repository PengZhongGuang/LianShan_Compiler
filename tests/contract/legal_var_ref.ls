module main;
// 期望退出码：6
// ENSURE: 返回契约（旧变量契约 T x = @(P)(E) 已废弃）
ENSURE:(result >= 0) ls_bit64 f:(ls_bit64)y {
    return y + 1;
}
ls_bit64 main:() {
    return f:5;
}
