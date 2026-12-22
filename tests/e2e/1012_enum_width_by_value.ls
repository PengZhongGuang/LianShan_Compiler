// 测试：枚举宽度按「成员取值最大值」决定（2026-11-24 改判据）
// 期望退出码：10
// 2026-11-24 修订：负数枚举已禁止，这里只用非负值。
// sizeByte 依次 1 1 2 4 8
module main;

extern ls_void ls_print_int:(ls_bit64)x;

bitSort W1 { w1a, w1b, w1c }        // 0..2    → 1
bitSort W2 { w2a = 200 }            // 200     → 1
bitSort W3 { w3a = 255 }            // 255     → 1
bitSort W4 { w4a = 256 }            // 256     → 2
bitSort W5 { w5a = 70000 }          //         → 4
bitSort W6 { w6a = 4294967296 }     // 2^32    → 8

open ls_bit64 main:() {
  ls_print_int:sizeByte(W1);
  ls_print_int:sizeByte(W2);
  ls_print_int:sizeByte(W3);
  ls_print_int:sizeByte(W4);
  ls_print_int:sizeByte(W5);
  ls_print_int:sizeByte(W6);
  return 10;
}
