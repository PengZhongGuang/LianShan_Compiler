// 数据类型指针 · 二级指针 &p / **pp 读写
module main;
ls_bit64 main(){
    ls_bit32 a = 45;
    ls_bit32 *p = &a;
    ls_bit32 **pp = &*p;   // 第二铁律：&p 禁止，用 &*p
    **pp = 77;             // 经两级写回 a
    return a;              // 77
}
