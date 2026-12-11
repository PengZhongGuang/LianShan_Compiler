// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/110_const_param_err.ls
// 测试：const 参数不可赋值
// 期望编译失败

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

fn bad(const ls_bit64 x){
    x = 10;   /* 应该报错 */
    return x;
}

ls_bit64 main(){
    return bad(5);
}