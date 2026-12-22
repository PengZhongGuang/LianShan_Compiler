// 数据类型指针 · T** 上 *pp 解引用得到一级指针（第二铁律：不能再复制一级指针）
module main;
ls_bit64 main(){
    ls_bit32 a = 45;
    ls_bit32 *p = &a;
    ls_bit32 **pp = &*p;
    **pp = 45;             // 经二级指针写回
    return a;              // 期望 45
}
