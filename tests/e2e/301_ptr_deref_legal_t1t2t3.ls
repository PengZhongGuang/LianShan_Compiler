// 指针解引用合法性检查 —— 立项表 T1/T2/T3 的合法项
// 来源：docs/指针解引用合法性检查_立项.md §2.1 §2.3
// 期望退出码：42
module main;

extern ls_void ls_print_int:(ls_bit64)x;
extern ls_bit64 ls_arena_init:(ls_bit64)s;
extern ls_mem * ls_alloc:(ls_bit64)s;

ls_bit32 gfun:(ls_bit32)a{
    return a + 1;
}

ls_bit64 main:(){
    ls_arena_init:1048576;
    ls_bit32 a = 17;
    ls_bit32 other = 3;
    ls_bit32 other2 = 4;
    ls_bit64 *p = &a;

    // T1：目标非指针 = 来源非指针（101 / 111）
    ls_mem m1 = a;
    ls_bit64 b1 = a;

    // T2：目标非指针 = 来源指针（201 / 202 / 211 / 212）
    ls_mem m2 = p;
    ls_mem m2b = *p;
    ls_bit64 b2 = p;
    ls_bit64 b3 = *p;

    // T3：目标指针 = 来源非指针（301 / 303 / 311 / 313）
    ls_mem m3 = ls_alloc:4;
    *m3 = a;
    *m3 = &other;   // 把 other 地址写进 m3 那块内存
    // 311 单独在 305 用例里验"指针 = 值"是**非法**（旧表把 311 列为对勾，
    // 与 §2.2「指针不能收值」冲突，以铁律为准）
    ls_bit64 *b5 = &b1;

    // T5：ls_mem 是修指针的唯一途径（402 / 403）—— 注意 *m4 里存的是地址
    ls_mem m4 = ls_alloc:4;
    *m4 = *p;
    *m4 = &other2;
    ls_bit64 *back = (ls_bit64*)m4;

    ls_bit32 *q = &b3;
    *q = 42;
    return b3;
}
