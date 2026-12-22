// 测试：枚举宽度按成员数自动决定（2026-11-24）
// 期望退出码：9
// 9 个成员 → ls_bit16（2 字节），不再是固定 8 字节
module main;
extern ls_void ls_print_int:(ls_bit64)x;
open bitSort E {
  v1 = 1,
  v2 = 2,
  v3 = 3,
  v4 = 4,
  v5 = 5,
  v6 = 6,
  v7 = 7,
  v8 = 8,
  v9 = 9
}
open ls_bit64 main:() {
  ls_print_int:sizeByte(E);
  E v = v9;
  ls_print_int:((ls_bit64)v);
  return v9;
}
