// tests/e2e/277_neg_literal.ls
// 目的：负数字面量 -7 / -1.5（2026-11-22 补齐，对齐 C 的一元减）
// 期望退出码：0（main 返回 0）
//
// 与 C 逐项对齐的语义：
//   -7           整数字面量取负（C：一元减 + 字面量）
//   -x           变量取负
//   -g()         函数返回值取负
//   -arr[0]      下标元素取负
//   - -7         双重取负 → 7
//   -(3 + 4)     括号表达式取负
//   -7 + 2 / -7 * -3 / -7 / 2 / 7 % -2   与普通运算优先级一致
//   -0x10        十六进制字面量取负
//   -1.5 / -f    浮点取负（走 IR_SUB_F，位模式正确）
//   边界：0 - 9223372036854775808 = INT64_MIN，不触发折叠溢出

module main;

extern ls_void ls_print_int:(ls_bit64)x;
extern ls_void ls_print_str:(ls_bit8*)buf,(ls_bit64)len;
extern ls_void ls_print_float:(ls_bit1_bit11_bit52)x;

ls_bit64 g:() { return 5; }

ls_void nl:() { ls_print_str:"\n",1; }

ls_bit64 main:() {
    // 非字面量操作数
    ls_bit64 x = 3;
    ls_print_int:(-x);          nl:;   // -3
    // ★ 2026-12-07 新铁律：实参里禁止嵌套调用 → 先存变量再传
    ls_bit64 gv = g:;
    ls_print_int:(-gv);         nl:;   // -5
    ls_bit64 arr[4];
    arr[0] = 10;
    ls_print_int:(-arr[0]);     nl:;   // -10

    // 字面量取负 + 优先级
    ls_print_int:(- -7);        nl:;   // 7
    ls_print_int:(-(3 + 4));    nl:;   // -7
    ls_print_int:(-7 + 2);      nl:;   // -5
    ls_print_int:(-7 * -3);     nl:;   // 21
    ls_print_int:(-7 / 2);      nl:;   // -3（向零截断）
    ls_print_int:(7 % -2);      nl:;   // 1（符号跟被除数）
    ls_print_int:(-0x10);       nl:;   // -16
    ls_print_int:(0 - -7);      nl:;   // 7

    // 边界：INT64_MIN（折叠时不能溢出）
    ls_bit64 lo = 0 - 9223372036854775808;
    ls_print_int:lo;          nl:;   // -9223372036854775808

    // 浮点取负
    ls_bit1_bit11_bit52 f = -1.5;
    ls_print_float:f;         nl:;   // -1.5
    ls_bit1_bit11_bit52 h = -f;
    ls_print_float:h;         nl:;   // 1.5
    ls_print_float:(-(2.5));    nl:;   // -2.5

    return 0;
}
