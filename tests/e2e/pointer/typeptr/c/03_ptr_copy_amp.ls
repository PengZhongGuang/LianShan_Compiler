// 数据类型指针 · *&p 复制指针
module main;
ls_bit64 main(){
    ls_bit32 a = 45;
    ls_bit32 *p = &a;
    ls_bit32 *q = *&p;     // 恒等于 p
    return q[0];           // 45
}
