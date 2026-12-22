// 数据类型指针 · 同类型直接赋值复制指针（提案要禁）
module main;
ls_bit64 main(){
    ls_bit32 a = 45;
    ls_bit32 *p = &a;
    ls_bit32 **q = &*p;    // 第二铁律：禁止指针同级复制
    return q[0];           // 45
}
