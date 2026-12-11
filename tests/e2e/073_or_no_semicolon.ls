// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/073_or_no_semicolon.ls
// 测试：or 链无 loopStop，命中后继续（独立 if 语义）

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

ls_bit64 main(){
    ls_bit64 x = 2;
    ls_bit64 result = 0;
    or (x >= 1) { result = result + 1; }
    or (x == 2) { result = result + 10; };
    or (x == 3) { result = result + 100; }
    return result;
}