// 指针解引用合法性检查 —— 立项表 T5 场景：结构体字段地址 + ls_mem 保管 + 取回
// 来源：docs/指针解引用合法性检查_立项.md §2.1 / §2.5
// 期望退出码：9
module main;

extern ls_void ls_print_int:(ls_bit64)x;
extern ls_bit64 ls_arena_init:(ls_bit64)s;

bitGroup Point {
    ls_bit32 x;
    ls_bit32 y;
};

ls_mem funSet:(Point*)p,v:(ls_bit32)v{
    (*p).x = v;
    (*p).y = 9;          // 先写字段
    return &(*p).y;      // 字段地址（403 的来源）
}

ls_bit32 funGet:(ls_mem)m{
    ls_bit32 *q = (ls_bit32*)m;   // 强转 + 解引用（§2.5）
    return *q;
}

ls_bit64 main:(){
    ls_arena_init:1048576;
    Point pt;
    pt.x = 0;
    pt.y = 0;
    ls_mem m = funSet:(&pt),v:7;
    return funGet:m;
}
