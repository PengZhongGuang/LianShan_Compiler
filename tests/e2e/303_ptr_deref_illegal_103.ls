// 指针解引用合法性检查 —— §2.2：`&p` 是二级，封顶在二级不许再戴帽子
// 期望编译失败：二级指针不能再取地址（三级）
module main;

ls_bit64 main:(){
    ls_bit32 a = 17;
    ls_bit64 *p = &a;
    ls_mem m = *&p;
    return 0;
}
