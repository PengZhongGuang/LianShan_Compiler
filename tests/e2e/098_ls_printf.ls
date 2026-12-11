// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/098_ls_printf.ls
// 测试：ls_printf（编译期格式化）
// 期望退出码：0

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 main(){
    ls_bit64 x = 42;
    ls_bit64 y = 255;

    ls_printf("x = %d, y = %x\n", x, y);

    return 0;
}