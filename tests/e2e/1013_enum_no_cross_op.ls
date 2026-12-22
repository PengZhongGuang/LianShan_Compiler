// 测试：不允许跨枚举运算（2026-11-24 定）
// 语义：值/类型相同不代表语义相同；谁的成员谁判断
// 期望编译失败
module main;

bitSort ls_bit16 E1 { E1A = 1 << 1, E1B = 2 << 2 }
bitSort ls_bit16 E2 { E2A = 2 << 1, E2B = 2 << 2 }

open ls_bit64 main:() {
  E1 e1 = E1A;
  E2 e2 = E2A;
  or (e1 & E2B) {      // 跨枚举位运算 → 报「枚举数据类型不匹配」
    return 1;
  };
  return 0;
}
