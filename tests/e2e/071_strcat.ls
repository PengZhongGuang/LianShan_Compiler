// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/071_strcat.ls
// 测试：字符串拼接
// 期望退出码：11

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

extern ls_bit64 ls_arena_init:(ls_bit64)size;
extern ls_bit64 ls_strcat:(ls_bit8*)a,b:(ls_bit8*)b;
extern ls_bit64 ls_strlen:(ls_bit8*)s;

ls_bit64 main(){
    ls_arena_init:4096;
    ls_bit8 *p = ls_strcat:"hello",b:" world";
    return ls_strlen:p;
}
