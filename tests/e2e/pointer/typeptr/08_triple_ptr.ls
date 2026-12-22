// 数据类型指针 · 三级指针 ***ppp 读写
module main;
ls_bit64 main(){
    ls_bit32 a = 45;
    ls_bit32 *p = &a;
    ls_bit32 **pp = &*p;
    ls_bit32 ***ppp = &**pp;
    ***ppp = 66;
    return a;              // 66
}
