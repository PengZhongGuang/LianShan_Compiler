// 数据类型指针 · const 指针（只读数据）
module main;
ls_bit64 main(){
    ls_bit32 a = 45;
    const ls_bit32 *cp = &a;
    return cp[0];          // 45，数据不可改
}
