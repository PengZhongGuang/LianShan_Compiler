// 数据类型指针 · 指针比较 == != < > <= >=
module main;
ls_bit64 main(){
    ls_bit32 a = 1;
    ls_bit32 *p = &a;
    ls_bit32 *q = &a;
    or (p == q) { return 1; };
    return 0;
}
