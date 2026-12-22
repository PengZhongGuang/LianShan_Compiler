// 交叉验证：局部变量赋值后 return（lldb rax=0x14d=333）；期望输出：333
module main;
ls_bit64 test:{
    ls_bit64 a = 333;
    return a;
}
ls_bit64 main:(){
    ls_bit64 _r = test:;
    ls_printf:("%d\n"), _r;
    return 0;
}
