// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/1001_ptr_addr.ls
// 期望退出码：42
//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 main(){
    ls_bit64 x = 10;
    ls_bit64 *p = &x;         // p 指向 x
    ls_bit64 **pp = &*p;       // pp 指向 p（T**）
    **pp = 42;                // 通过 pp 改 x
    return x;                 // 42
}