// 指针解引用合法性检查 —— 立项表 T6（函数传参合法）
// 来源：docs/指针解引用合法性检查_立项.md §2.2（指针只能走函数传参交给下一级）
// 期望退出码：20
module main;

ls_bit64 funB:(ls_bit16)a,(ls_bit64*)b{
    return a + *b;
}

ls_bit64 funA:(ls_bit16)a,(ls_bit64*)b{
    return funB:a,b;
}

ls_bit64 main:(){
    ls_bit16 a = 17;
    ls_bit64 *p1 = &a;
    return funA:3,p1;
}
