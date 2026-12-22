// 测试：枚举不允许负数（2026-11-24 定）
// 期望编译失败
// 注意：之前允许负值枚举，现改为编译报错「枚举不允许负数」
module main;

open bitSort Neg {
  A = -1,
  B = -128
}

open ls_bit64 main:() { return 0; }
