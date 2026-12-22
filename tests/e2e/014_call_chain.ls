// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/014_call_chain.ls
// 测试：函数调用链
// 期望退出码：11
//
// 语法说明：连山禁止实参中嵌套函数调用，需先存局部变量再传参。
//
module main;

ls_bit64 inc:(ls_bit64)x{
    return x + 1;
}

ls_bit64 add_ten:(ls_bit64)x{
    return x + 10;
}

ls_bit64 main:(){
    ls_bit64 t = add_ten:0;
    return inc:t;
}
