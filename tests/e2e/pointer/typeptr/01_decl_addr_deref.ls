// 数据类型指针 · #1 声明/取址/解引用读写
module main;
ls_bit64 main(){
    ls_bit32 a = 45;
    ls_bit32 *p = &a;      // 取址
    *p = 50;               // 解引用写
    ls_bit32 v = p[0];     // 经指针读
    return v;              // 50
}
