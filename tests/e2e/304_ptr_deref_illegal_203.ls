// 指针解引用合法性检查 —— 立项表 §2.2：二级帽子 = 封顶，再叠指针就是三级
// 期望编译失败：`**pm` 是三级（pm=ls_mem* 的再解一层），封顶在二级
module main;

extern ls_bit64 ls_arena_init:(ls_bit64)s;
extern ls_mem * ls_alloc:(ls_bit64)s;

ls_bit64 main:(){
    ls_arena_init:1048576;
    ls_bit32 a = 17;
    ls_bit64 *p = &a;
    ls_mem m2c = ls_alloc:4;
    ls_mem *pm = &m2c;
    **pm = p;
    return 0;
}
