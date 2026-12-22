// 测试：orNext 在 or 链外
// 期望编译失败
module main;

ls_bit64 main:(){
    orNext;       // ← 编译报错
    return 0;
}