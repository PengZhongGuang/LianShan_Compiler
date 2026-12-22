// 指针解引用合法性检查 —— 立项表 T4=411（指针 = 指针）
// 期望编译失败：同级复制，两个指针指向同一地址
module main;

ls_bit64 main:(){
    ls_bit32 a = 17;
    ls_bit64 *p = &a;
    ls_bit64 *b = p;
    return 0;
}
