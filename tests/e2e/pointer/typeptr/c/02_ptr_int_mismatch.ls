// 数据类型指针 · 指针 ← 整数（应报错，现静默放行→运行崩）
module main;
ls_bit64 main(){
    ls_bit32 a = 45;
    ls_bit32 *p = 5;       // 整数当地址
    return p[0];           // 现崩 139
}
