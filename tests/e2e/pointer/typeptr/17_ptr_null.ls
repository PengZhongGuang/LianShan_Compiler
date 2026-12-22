// 数据类型指针 · 空指针 0 / p==0 / 判空
module main;
ls_bit64 main(){
    ls_bit32 *p = 0;
    or (p == 0) { return 1; };
    return 0;
}
