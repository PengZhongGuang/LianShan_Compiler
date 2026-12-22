// tests/e2e/101_or_else_fallback.ls
//
// 测试：or 链的 or (1) 兜底臂（等价 C 的 else）
// 目的：验证「条件不成立时走兜底分支」，兜底臂始终执行
// 期望退出码：22
//
// 覆盖：
//   - or (v == 1) { ... } or (1) { ... };   v=5 → 走兜底臂
//   - 兜底臂可含变量赋值 + 赋值结果用于返回值
// 期望：echo $? 输出 22。

module main;

ls_bit64 main:(){
    ls_bit64 v = 5;
    ls_bit64 r = 0;
    or (v == 1) { r = 11; } or (1) { r = 22; };
    return r;
}
