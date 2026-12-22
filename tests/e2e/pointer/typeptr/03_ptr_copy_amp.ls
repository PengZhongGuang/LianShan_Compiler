// 数据类型指针 · *&p 复制指针
module main;
ls_bit64 main(){
    ls_bit32 a = 45;
    ls_bit32 *p = &a;
    ls_bit32 **q = &*p;    // 第二铁律：&*p 是一级指针地址，声明方多一级
    return q[0];           // 45
}
