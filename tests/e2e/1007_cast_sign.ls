// 测试：有符号/无符号 类型强转（对齐 C）
// 期望退出码：21
//
// 覆盖：
//   - ls_bool = signed char（1 字节），赋值/强转必须截断+符号扩展
//   - 有符号窄 -> 无符号宽（符号扩展）
//   - 无符号窄 -> 有符号宽（零扩展）
//   - 有符号 -> 无符号 的符号性登记（比较/移位/除法）
//
// 每个检查失败写入对应位，最终返回 21 表示全部通过。

module main;

extern ls_void ls_print_int:(ls_bit64)x;

ls_bit64 main:(){
    ls_bit64 ok = 1;

    // ---- 1. ls_bool 是 1 字节有符号 ----
    ls_bool b1 = 300;                       // C: 44
    or (b1 == 44) { } or (1) { ok = 0; };
    ls_bit64 v = 0x1FF;
    ls_bool b2 = (ls_bool)v;                // C: -1
    or (b2 == 0 - 1) { } or (1) { ok = 0; };

    // ---- 2. 有符号窄 -> 无符号宽（符号扩展）----
    ls_bit8_symbol s8 = 0 - 1;
    ls_bit64 u64 = (ls_bit64)s8;            // C: 0xFFFF...
    or (u64 == 0 - 1) { } or (1) { ok = 0; };

    // ---- 3. 有符号窄 -> 无符号窄（取低位）----
    ls_bit8_symbol s8b = 0 - 1;
    ls_bit8 u8 = (ls_bit8)s8b;              // C: 255
    or (u8 == 255) { } or (1) { ok = 0; };

    // ---- 4. 无符号窄 -> 有符号宽（零扩展）----
    ls_bit8 u8b = 0xFF;
    ls_bit64_symbol s64 = (ls_bit64_symbol)u8b;   // C: 255
    or (s64 == 255) { } or (1) { ok = 0; };

    // ---- 5. 强转后比较按目标符号性 ----
    ls_bit8 uu = (ls_bit8)(0 - 1);          // 255（无符号）
    or (uu > 100) { } or (1) { ok = 0; };
    ls_bit8_symbol ss = (ls_bit8_symbol)0xFF;   // -1（有符号）
    or (ss < 0) { } or (1) { ok = 0; };

    // ---- 6. 无符号右移 = 逻辑移位 ----
    ls_bit8 sh = 0x80;
    or ((sh >> 1) == 64) { } or (1) { ok = 0; };

    // ---- 7. 有符号右移 = 算术移位 ----
    ls_bit8_symbol shs = 0x80;              // -128
    or ((shs >> 1) == 0 - 64) { } or (1) { ok = 0; };

    // ---- 8. 有符号16 -> 无符号8 ----
    ls_bit16_symbol f = 0 - 200;
    or ((ls_bit8)f == 56) { } or (1) { ok = 0; };

    // ---- 9. 位宽不变强转只改符号性 ----
    ls_bit64 m = 0 - 1;
    ls_bit64_symbol sm = (ls_bit64_symbol)m;   // -1
    or (sm == 0 - 1) { } or (1) { ok = 0; };

    or (ok == 1) { return 21; } or (1) { return 0; };
}
