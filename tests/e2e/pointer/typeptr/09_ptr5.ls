// 数据类型指针 · 五级指针 *****z 读写
module main;
ls_bit64 main(){
    ls_bit32 a = 45;
    ls_bit32 *p = &a;
    ls_bit32 **pp = &*p;
    ls_bit32 ***ppp = &**pp;
    ls_bit32 ****pppp = &***ppp;
    ls_bit32 *****z = &****pppp;
    *****z = 55;
    return a;              // 55
}
