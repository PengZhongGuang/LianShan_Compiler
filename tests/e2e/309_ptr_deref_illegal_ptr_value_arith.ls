// 指针解引用合法性检查 —— §2.3 指针与值禁止运算/比较
// 期望编译失败：指针 > 值
module main;

ls_bit64 main:(){
    ls_bit32 a = 17;
    ls_bit64 *p = &a;
    ls_bit64 r = p > 1;
    return 0;
}
