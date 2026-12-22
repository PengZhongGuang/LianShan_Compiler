// 指针解引用合法性检查 —— 立项表 T4=413（指针 = &指针）
// 期望编译失败：&p 是二级指针，封顶在二级不许再戴帽子
module main;

ls_bit64 main:(){
    ls_bit32 a = 17;
    ls_bit64 *p = &a;
    ls_bit64 *b3 = &p;
    return 0;
}
