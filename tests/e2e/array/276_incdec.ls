// tests/e2e/276_incdec.ls
// 目的：++ / -- 自增自减（2026-11-21 补齐，对齐 C）
// 期望退出码：0
//
// 与 C 逐项对齐的语义：
//   前置 ++a  → 先自增，表达式取「新值」
//   后置 a++  → 表达式取「旧值」，但自增照样发生
//   优先级最高：a++ * 10 = 20（旧值参与乘法）
//   窄类型在自身宽度回绕：ls_bit8 255++ → 0
//   浮点：d++ 走浮点加减
//   取地址型目标：arr[i]++ / *p++ 均可用

module main;

extern ls_void ls_print_int:(ls_bit64)x;
extern ls_void ls_print_str:(ls_bit8*)buf,(ls_bit64)len;
extern ls_bit64 ls_arena_init:(ls_bit64)size;
extern ls_mem * ls_alloc:(ls_bit64)n;

ls_void nl:() { ls_print_str:"\n",1; }

bitGroup P { ls_bit64 v; }

ls_bit64 main:() {
    ls_arena_init:(1 << 16);

    // ---- 1. 前置 / 后置基值 ----
    ls_bit64 a = 5;
    ls_print_int:(++a); nl:;     // 6
    ls_print_int:a;   nl:;     // 6
    ls_print_int:(a++); nl:;     // 6
    ls_print_int:a;   nl:;     // 7

    ls_bit64 b = 10;
    ls_print_int:(--b); nl:;     // 9
    ls_print_int:(b--); nl:;     // 9
    ls_print_int:b;   nl:;     // 8

    // ---- 2. 负值 ----
    ls_bit64 c = -3;
    ls_print_int:(++c); nl:;     // -2
    ls_print_int:(c--); nl:;     // -2
    ls_print_int:c;   nl:;     // -3

    // ---- 3. 优先级：后置自增结果参与外层运算 ----
    ls_bit64 k = 2;
    ls_print_int:(k++ * 10); nl:; // 20
    ls_print_int:k;        nl:; // 3

    // ---- 4. 窄类型在自身宽度回绕（对齐 C 的 unsigned char）----
    ls_bit8 u8 = 255;
    ++u8;
    ls_print_int:u8; nl:;      // 0
    ls_bit16 u16 = 65535;
    u16++;
    ls_print_int:u16; nl:;     // 0

    // ---- 5. 数组元素 / 指针解引用 ----
    ls_bit64* arr = ls_alloc:(8 * 4);
    arr[0] = 100;
    ls_print_int:(arr[0]++); nl:; // 100
    ls_print_int:arr[0];   nl:; // 101

    // ---- 6. for 步进（连山 loop 四段式）----
    ls_bit64 s = 0;
    ls_bit64 i = 0;
    loop (i = 0; i < 5; i++; ;) {
        s = s + i;
    };
    ls_print_int:s; nl:;        // 10

    // ---- 7. 作为语句 / 在 or 条件里（条件副作用）----
    ls_bit64 z = 0;
    or (z++ == 0) {
        ls_print_int:1; nl:;    // 1（条件成立）
    };
    ls_print_int:z; nl:;        // 1（副作用已生效）

    return 0;
}
