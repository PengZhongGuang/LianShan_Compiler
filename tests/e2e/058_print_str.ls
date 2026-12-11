// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/058_print_str.ls
// 测试：输出字符串
// 期望退出码：0

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

extern ls_void ls_print_str:(ls_bit8*)buf,len:(ls_bit64)len;

ls_bit64 main(){
    ls_print_str:"hello\n",len:6;
    return 0;
}
