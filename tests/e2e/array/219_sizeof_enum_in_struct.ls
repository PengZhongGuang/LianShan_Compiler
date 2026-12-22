// 期望退出码：37
// ★ 2026-11-25（§3.22）：枚举当结构体成员 / 数组元素时，sizeByte 取元素宽度。
//   C 对照：struct { E8 e; E32 f; uint8 c; } → 12 / 1 / 4；E32 arr[4] → 16 / 4。
module t219_sizeof_enum_in_struct;

extern ls_void ls_print_int:(ls_bit64)x;

bitSort ls_bit8  E8  { A8,  B8  }
bitSort ls_bit32 E32 { A32, B32 }
bitGroup SG { E8 e; E32 f; ls_bit8 c; }

ls_bit64 main:() {
    E32 arr[4];
    arr[0] = A32;
    SG g;
    g.e = A8;
    g.f = A32;
    /* arr=16, arr[0]=4, g=12, g.e=1, g.f=4 → 16+4+12+1+4 = 37 */
    return sizeByte(arr) + sizeByte(arr[0]) + sizeByte(g)
         + sizeByte(g.e) + sizeByte(g.f);
}
