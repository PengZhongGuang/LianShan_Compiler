// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/068_char_at.ls
// 测试：ls_char_at
// 期望退出码：97

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

extern ls_bit64 ls_char_at:(ls_bit8*)s,i:(ls_bit64)i;

ls_bit64 main(){
    return ls_char_at:"abc",i:0;
}
