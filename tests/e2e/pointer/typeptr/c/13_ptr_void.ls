// 数据类型指针 · ls_mem*（void*）互转
module main;
ls_bit64 main(){
    ls_bit64 a = 45;
    ls_bit64 *p = &a;
    ls_mem *m = p;         // T* → ls_mem*
    ls_bit64 *q = m;       // ls_mem* → T*
    return q[0];           // 45
}
