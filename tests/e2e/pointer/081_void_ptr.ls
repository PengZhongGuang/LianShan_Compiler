// 测试：ls_mem* 指针（等价 C 的 void*）
// 期望退出码：42
//
// 规则 3.4：形参 ls_mem* 只收 ls_mem*（void* 只和 void* 互转）。
//   要具体类型，进函数体第一件事就是 `Box *bp = p;`（RHS 位置，对齐 C 的 void* 隐式赋值）。

module main;

bitGroup Box {
    ls_bit64 val;
}

ls_bit64 get_val:(ls_mem*)p
// [v3.1 已废弃 EnterMust] 原消息：p cannot be NULL
{
    or (p == 0) { return 0; };
    Box *bp = p;
    return bp.val;
}

ls_bit64 main:(){
    Box b;
    b.val = 42;
    ls_mem *m = &b;
    return get_val:m;
}
