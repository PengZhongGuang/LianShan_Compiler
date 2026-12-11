// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/101_enum.ls
// 测试：enum
// 期望退出码：42

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

bitSort Color {
    RED   = 0,
    GREEN = 1,
    BLUE  = 42
}

ls_bit64 main(){
    return BLUE;
}