// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/003_if.ls
//
// 测试：if/else 条件分支
// 目的：验证条件判断、标签跳转、分支合并
// 期望退出码：1
//
// 覆盖：
//   - 变量声明 + 初始化（ls_bit64 x = 5）
//   - 比较运算（x > 3）
//   - if/else 分支
//   - 标签生成与跳转
//   - 两个分支都返回
// 期望：echo $? 输出 1。

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 main(){
    ls_bit64 x = 5;
    or (x > 3) {
        return 1;
    } or (1) {
        return 0;
    };
}