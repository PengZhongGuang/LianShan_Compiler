// 数据类型指针 · 指针作形参 / 二次指针形参修改调用方指针
module main;
ls_void set(ls_bit32 *x){ x[0] = 33; }
ls_void clear(ls_bit32 **x){ **x = 44; }
ls_bit64 main(){
    ls_bit32 a = 0;
    ls_bit32 *p = &a;
    set(p);
    clear(&*p);            // 第二铁律：&p 禁止
    return a;              // 44
}
