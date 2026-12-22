// 期望退出码：0
// ★ 2026-11-25（§3.22）：sizeByte(枚举类型) 与 sizeByte(枚举变量) 必须一致，
//   且与 C 的 sizeof 对齐：E8→1、E16→2、E32→4、E64→8。
module t218_sizeof_enum_type_matches_var;

bitSort ls_bit8  E8  { A8,  B8  }
bitSort ls_bit16 E16 { A16, B16 }
bitSort ls_bit32 E32 { A32, B32 }
bitSort ls_bit64 E64 { A64, B64 }

ls_bit64 main:() {
    E8  a = A8;
    E16 b = A16;
    E32 c = A32;
    E64 d = A64;
    ls_bit64 diff = 0;
    or (sizeByte(E8)  != sizeByte(a)) { diff = diff + 1; };
    or (sizeByte(E16) != sizeByte(b)) { diff = diff + 1; };
    or (sizeByte(E32) != sizeByte(c)) { diff = diff + 1; };
    or (sizeByte(E64) != sizeByte(d)) { diff = diff + 1; };
    return diff;   /* 期望 0 */
}
