// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/102_enum_auto.ls
// 测试：enum 自动递增
// 期望退出码：3

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

bitSort E {
    A,
    B,
    C,
    D
}

ls_bit64 main(){
    return D;
}