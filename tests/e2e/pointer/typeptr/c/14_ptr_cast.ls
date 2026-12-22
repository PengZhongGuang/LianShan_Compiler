// 数据类型指针 · 显式指针强转 (T*)expr
module main;
ls_bit64 main(){
    ls_bit32 a = 45;
    ls_bit32 *p = &a;
    ls_bit16 *q = (ls_bit16 *)p;
    return q[0];           // 45（小端低 16 位）
}
