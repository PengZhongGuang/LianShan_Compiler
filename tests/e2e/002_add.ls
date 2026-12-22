// tests/e2e/002_add.ls
//
// 测试：函数调用 + 加法
// 目的：验证函数声明、参数传递、函数调用、返回值
// 期望退出码：7
//
// 覆盖：
//   - 多函数声明
//   - 函数参数（a, b）
//   - 函数调用（add(3, 4)）
//   - 二元加法
//   - 参数从 rdi/rsi 搬到栈槽
//   - 返回值从 rax 传回
//  echo $? 输出 7。
module main;

ls_bit64 add:(ls_bit64)a,(ls_bit64)b{
    return a + b;
}

ls_bit64 main:(){
    return add:3,4;
}