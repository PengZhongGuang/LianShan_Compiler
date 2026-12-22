// 指针解引用合法性检查 —— 立项表 T3=311（指针 = 非指针值）
// 期望编译失败：返回值当成地址塞给指针
module main;

ls_bit64 main:(){
    ls_bit32 a = 17;
    ls_bit64 *b = a;
    return 0;
}
