// 数据类型指针 · T** 上 pp[0][0]（已知 BUG 指针-004）
module main;
ls_bit64 main(){
    ls_bit32 a = 45;
    ls_bit32 *p = &a;
    ls_bit32 **pp = &*p;
    return pp[0][0];       // 期望 45
}
