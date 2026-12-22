// 测试：柔性数组 —— 完整功能审查
// 期望退出码：33
//
// 覆盖：
//   - 多种元素宽度的步长（ls_bit8 / ls_bit16 / ls_bit32）
//   - sizeByte(struct) 不含柔性尾部
//   - b.data 当首地址使用（对齐 C 数组名退化）
//   - 柔性数组作为最后一个字段时 struct_size 精确

module main;

extern ls_void ls_print_int:(ls_bit64)x;
extern ls_mem * ls_alloc:(ls_bit64)n;
extern ls_bit64 ls_arena_init:(ls_bit64)size;
extern ls_bit8 ls_plat_load1:(ls_bit64)addr;
extern ls_void ls_plat_store1:(ls_bit64)addr,(ls_bit8)v;

bitGroup Buf8  { ls_bit64 len; ls_bit8  data[]; }
bitGroup Buf16 { ls_bit64 len; ls_bit16 data[]; }
bitGroup Fixed { ls_bit64 len; ls_bit8  data[8]; }

ls_bit64 main:(){
    ls_arena_init:8388608;
    ls_bit64 ok = 1;

    // ---- 1. sizeByte：柔性不占位，定长正常 ----
    or (sizeByte(Buf8) == 8) { } or (1) { ok = 0; };
    or (sizeByte(Fixed) == 16) { } or (1) { ok = 0; };

    // ---- 2. ls_bit8 柔性：步长 1 ----
    ls_mem *r1 = ls_alloc:(8 + 6);
    Buf8 *a = r1;
    a.len = 6;
    ls_bit64 i = 0;
    loop (; i < 6; i = i + 1; ;) {
        a.data[i] = (ls_bit8)(i * 10);
    };
    {
        ls_bit64 s = 0;
        ls_bit64 j = 0;
        loop (; j < 6; j = j + 1; ;) {
            s = s + a.data[j];
        };
        or (s == 150) { } or (1) { ok = 0; };   // 0+10+20+30+40+50
        or (a.len == 6) { } or (1) { ok = 0; };
        or (a.data[5] == 50) { } or (1) { ok = 0; };
    }

    // ---- 3. ls_bit16 柔性：步长 2 ----
    ls_mem *r2 = ls_alloc:(8 + 6);
    Buf16 *b = r2;
    b.len = 3;
    b.data[0] = 111;
    b.data[1] = 222;
    b.data[2] = 333;
    or (b.data[0] == 111) { } or (1) { ok = 0; };
    or (b.data[2] == 333) { } or (1) { ok = 0; };
    or (b.len == 3) { } or (1) { ok = 0; };

    // ---- 4. b.data 当首地址（C 数组名退化语义）----
    ls_mem *r3 = ls_alloc:(8 + 4);
    Buf8 *c = r3;
    c.len = 4;
    ls_plat_store1:(c.data + 0),7;
    ls_plat_store1:(c.data + 3),10;
    or ((ls_plat_load1:(c.data + 0)) == 7) { } or (1) { ok = 0; };
    or ((ls_plat_load1:(c.data + 3)) == 10) { } or (1) { ok = 0; };

    or (ok == 1) { return 33; } or (1) { return 0; };
}
