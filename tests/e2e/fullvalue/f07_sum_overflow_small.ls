// 交叉验证：200+250=450（>255，验完整值非截断）；期望输出：450
module main;
ls_bit64 test:{
    ls_bit64 x[8];
    x[2]=200; x[3]=250;
    return x[2] + x[3];
}
ls_bit64 main:(){
    ls_bit64 _r = test:;
    ls_printf:("%d\n"), _r;
    return 0;
}
