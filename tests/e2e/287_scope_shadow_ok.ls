// tests/e2e/287_scope_shadow_ok.ls
// 目的：多枚举共存 + 函数体内命名唯一（2026-11-22 收紧 §4.5 后重写）
//       原用例测「内层块遮蔽合法」，现规则下遮蔽已非法，故改为同等覆盖度的合法用例。
// 期望退出码：0

module main;
extern ls_void ls_print_int:(ls_bit64)x;
extern ls_void ls_print_str:(ls_bit8*)b,(ls_bit64)n;

bitSort Color { RED = 1, GREEN = 2, BLUE = 4 }
bitSort Mode { ON = 0, OFF = 1 }

ls_bit64 main:() {
    ls_bit64 x = 1;        // 函数体内只有一个 x
    {
        x = 2;             // 块内改写外层变量（合法，不新声明）
        ls_print_int:x;   // 2
        ls_print_str:" ",1;
    }
    ls_print_int:x;       // 2
    ls_print_str:" ",1;
    ls_print_int:((ls_bit64)BLUE);    // 4
    ls_print_str:" ",1;
    ls_print_int:((ls_bit64)OFF);     // 1
    ls_print_str:" ",1;

    return 0;                  // 输出: 2 2 4 1
}
