// 局部数组常量下标；期望输出：333
module main;
ls_bit64 test:{
    ls_bit64 x[8];
    x[2] = 333;
    return x[2];
}
ls_bit64 main:(){
    ls_bit64 _r = test:;
    ls_printf:("%d\n"), _r;
    return 0;
}
