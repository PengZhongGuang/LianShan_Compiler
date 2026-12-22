// 指针解引用合法性检查 —— 立项表 T1=102
// 期望编译失败：ls_mem 目标收到的是「值」（解引用标量得到值）
module main;

ls_bit64 main:(){
    ls_bit32 a = 17;
    ls_mem m1 = *a;
    return 0;
}
