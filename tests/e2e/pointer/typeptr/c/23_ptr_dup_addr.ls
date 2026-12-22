// 数据类型指针 · 指针变量的地址可复制多份 &p
module main;
ls_bit64 main(){
    ls_bit32 a = 45;
    ls_bit32 *p = &a;
    ls_bit32 **p1 = &p;
    ls_bit32 **p2 = &p;
    or (p1 == p2) { return 1; };
    return 0;
}
