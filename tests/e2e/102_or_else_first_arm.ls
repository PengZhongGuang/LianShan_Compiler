// tests/e2e/102_or_else_first_arm.ls
//
// 测试：or 链第一臂命中时不走兜底臂
// 目的：验证兜底臂只在前面条件都不成立时执行
// 期望退出码：11
//
// 覆盖：
//   - or (v == 5) { r = 11; } or (1) { r = 22; };   v=5 → 第一臂命中 → r=11
// 期望：echo $? 输出 11。

module main;

ls_bit64 main:(){
    ls_bit64 v = 5;
    ls_bit64 r = 0;
    or (v == 5) { r = 11; } or (1) { r = 22; };
    return r;
}
