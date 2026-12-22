// 指针解引用合法性检查 —— §2.2 指针禁止算术
// 期望编译失败：指针 + 指针
module main;

ls_bit64 main:(){
    ls_bit32 a = 1;
    ls_bit32 b = 2;
    ls_bit64 *pa = &a;
    ls_bit64 *pb = &b;
    ls_bit64 *pc = pa + pb;
    return 0;
}
