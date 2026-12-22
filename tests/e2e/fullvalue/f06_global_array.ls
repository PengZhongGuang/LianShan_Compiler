// 全局数组 garr[i]；期望输出：333
module main;
ls_bit64 garr[8];
ls_bit64 test_glob:(ls_bit64)i{
    garr[0]=111; garr[1]=222; garr[2]=333;
    return garr[i];
}
ls_bit64 main:(){
    ls_bit64 _r = test_glob:2;
    ls_printf:("%d\n"), _r;
    return 0;
}
