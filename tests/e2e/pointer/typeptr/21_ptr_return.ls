// 数据类型指针 · 函数返回指针
module main;
extern ls_bit64 ls_alloc(ls_bit64 n);
ls_bit32 *mk(){ ls_bit32 *p = ls_alloc(4); p[0] = 21; return p; }
ls_bit64 main(){
    ls_bit32 *q = mk();
    return q[0];           // 21
}
