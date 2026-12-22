// 钉死同源：期望随写入值变化（444 而非固定 77）；期望输出：444
module main;
ls_bit64 test:{
    ls_bit64 x[8];
    x[2] = 444;
    return x[2];
}
ls_bit64 main:(){
    ls_bit64 _r = test:;
    ls_printf:("%d\n"), _r;
    return 0;
}
