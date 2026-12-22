// 数据类型指针 · 同一地址禁止出现两个指针（&p 与 &*p 都取 p 的地址）
module main;
ls_bit64 main(){
    ls_bit32 a = 45;
    ls_bit32 *p = &a;
    ls_bit32 **p1 = &*p;    // 合法：声明方比 p 多一级
    ls_bit32 ***p2 = &**p1;  // 合法：p1 是 2 级，写满 2 个 *
    or (**p1 == a) { return 1; };
    return 0;
}
