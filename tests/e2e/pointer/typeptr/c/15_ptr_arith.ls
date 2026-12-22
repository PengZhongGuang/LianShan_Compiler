// 数据类型指针 · 指针算术 p+i / p-i / p++
module main;
ls_bit64 main(){
    ls_bit32 a = 0;
    ls_bit32 *p = &a;
    p = p + 1;             // 现不按元素宽度缩放（+1 字节）
    return 0;
}
