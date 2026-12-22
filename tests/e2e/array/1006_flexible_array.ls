// 测试：柔性数组（flexible array member），对齐 C99
// 期望退出码：1
//
// 覆盖：
//   - bitGroup 字段 `T name[]` 语法
//   - 柔性数组不占 struct_size（只算到前一个字段）
//   - 堆上分配「头 + 尾巴」后按 elem_width 步进读写
//   - 长度由业务字段自己记录（这里用 len）
//
// 布局：Buf { ls_bit64 len; ls_bit8 data[]; }
//   offsetof(data) = 8，分配 8 + 16 = 24 字节
//   写入 data[i] = i + 1，读回求和 = 1+2+...+16 = 136

module main;

extern ls_void ls_print_int:(ls_bit64)x;
extern ls_mem * ls_alloc:(ls_bit64)n;
extern ls_bit64 ls_arena_init:(ls_bit64)size;

bitGroup Buf {
    ls_bit64 len;
    ls_bit8 data[];
}

ls_bit64 main:(){
    ls_arena_init:8388608;

    ls_mem *raw = ls_alloc:24;     // 8 字节头 + 16 字节尾巴
    Buf *b = raw;
    b.len = 16;

    ls_bit64 i = 0;
    loop (; i < 16; i = i + 1; ;) {
        b.data[i] = (ls_bit8)(i + 1);
    };

    ls_bit64 sum = 0;
    ls_bit64 j = 0;
    loop (; j < 16; j = j + 1; ;) {
        sum = sum + b.data[j];
    };

    or (sum == 136) {
    } or (1) {
        return 0;
    };
    or (b.len == 16) {
    } or (1) {
        return 2;
    };
    or (b.data[0] == 1) {
    } or (1) {
        return 3;
    };
    or (b.data[15] == 16) {
    } or (1) {
        return 4;
    };

    return 1;
}
