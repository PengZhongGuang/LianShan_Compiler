// 数据类型指针 · 指针算术按元素宽度缩放（堆数组基准）
module main;
extern ls_bit64 ls_alloc(ls_bit64 n);
ls_bit64 main(){
    ls_bit32 *buf = ls_alloc(16);
    buf[0] = 45; buf[2] = 7;
    ls_bit32 *p = buf;
    p = p + 2;
    return p[0];           // 期望 7
}
