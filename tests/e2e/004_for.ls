// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/004_for.ls
//
// 测试：for 循环 + 累加
// 目的：验证循环初始化、条件、步进、循环体、累加
// 期望退出码：45
//
// 覆盖：
//   - for 循环（init 为空，i 在循环外声明）
//   - 循环条件（i < 10）
//   - 步进（i = i + 1）
//   - 循环体（sum = sum + i）
//   - 累加变量（sum）
//   - 循环标签生成
//   - 循环退出后的 return
// 期望：echo $? 输出 45。

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 main(){
    ls_bit64 sum = 0;
    ls_bit64 i = 0;
    loop (; i < 10; i = i + 1; ;) {
        sum = sum + i;
    };
    return sum;
}