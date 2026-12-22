// *p=&x; p[i] 常量下标；期望输出：333
module main;
ls_bit64 test_local:(ls_bit64)i{
    ls_bit64 x[8];
    ls_bit64 *a = &x;
    a[0]=111; a[1]=222; a[2]=333;
    return a[i];
}
ls_bit64 main:(){
    ls_bit64 _r = test_local:2;
    ls_printf:("%d\n"), _r;
    return 0;
}
