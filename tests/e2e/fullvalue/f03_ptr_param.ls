// 指针形参下标 a[i]；期望输出：333
module main;
ls_bit64 test_p:(ls_bit64*)a,(ls_bit64)i{
    a[0] = 111; a[1] = 222; a[2] = 333;
    return a[i];
}
ls_bit64 main:(){
    ls_bit64 x[8];
    ls_bit64 *buf = &x;
    ls_bit64 _r = test_p:buf,2;
    ls_printf:("%d\n"), _r;
    return 0;
}
