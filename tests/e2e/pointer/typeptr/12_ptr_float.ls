// 数据类型指针 · 浮点指针（已知：pd[0] 写后运行崩）
module main;
extern ls_bit64 ls_print_int(ls_bit64 x);
ls_bit64 main(){
    ls_bit1_bit11_bit52 d = 1.5;
    ls_bit1_bit11_bit52 *pd = &d;
    ls_print_int(1);       // 用一句 int 打印避免与浮点输出纠结
    pd[0] = 2.5;           // 现崩 139
    return 0;
}
