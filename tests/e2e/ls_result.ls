// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/ls_result.ls
// 连山底层库 —— Result 类型（测试用头文件）
//
// 对应 C 版：ls_libc_result.h
//


//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module ls_result;

open bitGroup LS_Result {
    ls_bit64 code;   /* 0 = OK，非 0 = 错误码 */
    ls_bit64 value;   /* 成功时的值 */
}

 open  const ls_bit64 LS_OK = 0;
 open  const ls_bit64 LS_ERR_NULL_PTR = 1;
 open  const ls_bit64 LS_ERR_OOM = 2;
 open  const ls_bit64 LS_ERR_INVALID = 3;
 open  const ls_bit64 LS_ERR_NOT_FOUND = 4;
 open  const ls_bit64 LS_ERR_PERMISSION = 5;