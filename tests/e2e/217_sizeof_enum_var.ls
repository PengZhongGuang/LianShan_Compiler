// 期望退出码：15
// ★ 2026-11-25（§3.22 / §6.10）：sizeByte(枚举**变量**) 必须等于枚举宽度。
//   原缺陷：sizeof_var_binding 用的 elem_size_by_name 没有枚举分支 →
//   返回 0 → 回退到 elem_size 默认值 8，于是 E8 变量报 8（应 1）、
//   E32 变量报 8（应 4）。sizeByte(枚举**类型**) 一直是对的。
//   C 对照：sizeof(E8_t)=1、sizeof(E32_t)=4。
module t217_sizeof_enum_var;

extern ls_void ls_print_int:(ls_bit64)x;

bitSort ls_bit8  E8  { A8,  B8  }
bitSort ls_bit16 E16 { A16, B16 }
bitSort ls_bit32 E32 { A32, B32 }
bitSort ls_bit64 E64 { A64, B64 }

ls_bit64 main:() {
    E8  a = A8;
    E16 b = A16;
    E32 c = A32;
    E64 d = A64;
    /* 1 + 2 + 4 + 8 = 15 */
    return sizeByte(a) + sizeByte(b) + sizeByte(c) + sizeByte(d);
}
