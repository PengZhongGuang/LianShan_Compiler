// 测试：强制类型转换（与 C 对齐）
// 期望退出码：42
//
// 覆盖：宽→窄截断、窄→宽扩展、无符号/有符号、64→32→64 往返
// 全部数值以 C 的语义为准：
//   (uint8_t)300   = 44      截断取低 8 位
//   (uint8_t)0xFF  = 255     无符号
//   (int8_t)200    = -56     有符号符号扩展
//   (uint32_t)0x1122334455667788 = 0x55667788 = 1432778632

module main;

extern ls_void ls_print_int:(ls_bit64)x;

ls_bit64 main:(){
    ls_bit64 v = 0x1122334455667788;

    // 宽 → 窄：取低 8/16/32 位（无符号 ls_bit8/16/32）
    ls_bit8  b8  = (ls_bit8)v;
    ls_bit16 b16 = (ls_bit16)v;
    ls_bit32 b32 = (ls_bit32)v;

    // 窄 → 宽：零扩展
    ls_bit64 w8  = (ls_bit64)b8;
    ls_bit64 w16 = (ls_bit64)b16;
    ls_bit64 w32 = (ls_bit64)b32;

    // 有符号窄类型：200 → -56
    ls_bit64 two = 200;
    ls_bit8_symbol s8 = (ls_bit8_symbol)two;
    ls_bit64 back_s = (ls_bit64)s8;

    // 赋值截断：300 → 44（2026-11-24 新规：窄位不能静默截断，必须显式强转）
    ls_bit8 t = (ls_bit8)300;

    // ls_bit32 变量直接 return（隐式提升，与 C 一致）
    ls_bit32 ret32 = 42;

    or (b8 == 0x88) {
    } or (1) {
        return 1;
    };
    or (b16 == 0x7788) {
    } or (1) {
        return 2;
    };
    or (b32 == 0x55667788) {
    } or (1) {
        return 3;
    };
    or (w8 == 0x88) {
    } or (1) {
        return 4;
    };
    or (w16 == 0x7788) {
    } or (1) {
        return 5;
    };
    or (w32 == 0x55667788) {
    } or (1) {
        return 6;
    };
    or (back_s == 0xFFFFFFFFFFFFFFC8) {
    } or (1) {
        return 7;
    };
    or (t == 44) {
    } or (1) {
        return 8;
    };

    return ret32;
}
