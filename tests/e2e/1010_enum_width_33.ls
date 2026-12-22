// 测试：枚举宽度按成员数自动决定（2026-11-24）
// 期望退出码：33
// 33 个成员 → 8 字节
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
  v9 = 9,
  v10 = 10,
  v11 = 11,
  v12 = 12,
  v13 = 13,
  v14 = 14,
  v15 = 15,
  v16 = 16,
  v17 = 17,
  v18 = 18,
  v19 = 19,
  v20 = 20,
  v21 = 21,
  v22 = 22,
  v23 = 23,
  v24 = 24,
  v25 = 25,
  v26 = 26,
  v27 = 27,
  v28 = 28,
  v29 = 29,
  v30 = 30,
  v31 = 31,
  v32 = 32,
  v33 = 33
}

open ls_bit64 main:() {
  ls_print_int:sizeByte(E);
  E v = v33;
  ls_print_int:((ls_bit64)v);
  return v33;
}
