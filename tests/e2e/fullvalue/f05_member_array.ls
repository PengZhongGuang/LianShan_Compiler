// 结构体成员数组 b.k[i]；期望输出：333
module main;
bitGroup Buf { ls_bit64 k[8]; }
ls_bit64 test_mem(ls_bit64 i){
    Buf b;
    b.k[0]=111; b.k[1]=222; b.k[2]=333;
    return b.k[i];
}
ls_bit64 main(){ ls_printf("%d\n", test_mem(2)); return 0; }
