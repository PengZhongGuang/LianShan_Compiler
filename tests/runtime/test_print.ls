// tests/runtime/test_print.ls
// 目的：连山版整数/十六进制格式化（nprint.ls 的 ls_nprint_int / ls_nprint_hex）
//       与 C 版 ls_print_int / ls_print_hex 输出逐字节一致
// 用法：bash tests/runtime/run_diff.sh print
// 期望：两侧输出逐字节一致
//
// ⚠️ 测试源码只有一份，两侧的符号绑定不同：
//   C 侧：run_diff.sh 把 "ls_nprint_" 改写成 "ls_print_"（用 .s 版实现）
//   LS 侧：链接连山版 print 模块，直接解析到 ls_nprint_*
// 所以这里只写 extern 声明，不能写同名的函数定义（连山 sema 会报返回类型歧义）。

module main;

// ⚠️ 注意：**不要**在这里 extern ls_print_str / ls_print_ln。
//    原因（实测踩坑）：macOS ld-classic 在这种「undefined 由第二个 .o 提供、
//    而这个 .o 的符号表顺序比较特殊」的情况下，会把 undefined 集合快照住，
//    已经链接进来的 _ls_print_str / _ls_print_ln 仍被判为 undefined。
//    连山编译器只要发现函数调用了没声明的名字就会自动 extern，
//    所以直接调用即可，删掉显式声明反而能正常链接。
//    （ls_nprint_* 是外部符号，两个编译器都必须声明，见下）
extern ls_bit64 ls_alloc(ls_bit64 n);
extern ls_bit64 ls_arena_init(ls_bit64 n);

extern ls_bit64 ls_nprint_int(ls_bit64 x);
extern ls_bit64 ls_nprint_hex(ls_bit64 x);

ls_bit64 main(){
    ls_arena_init(65536);

    ls_nprint_int(0);           nl();
    ls_nprint_int(7);           nl();
    ls_nprint_int(-7);          nl();
    ls_nprint_int(9);           nl();
    ls_nprint_int(10);          nl();
    ls_nprint_int(-10);         nl();
    ls_nprint_int(99);          nl();
    ls_nprint_int(100);         nl();
    ls_nprint_int(1234567890);  nl();
    ls_nprint_int(-1234567890); nl();
    ls_nprint_int(2147483647);  nl();
    ls_nprint_int(1000000007);  nl();
    ls_nprint_int(9223372036854775807); nl();

    ls_nprint_hex(0);           nl();
    ls_nprint_hex(1);           nl();
    ls_nprint_hex(15);          nl();
    ls_nprint_hex(16);          nl();
    ls_nprint_hex(255);         nl();
    ls_nprint_hex(305419896);   nl();   // 0x12345678
    return 0;
}

// 换行：通过 extern 声明后再调 ls_print_str（连山要求在**调用点之前**声明）
extern ls_bit64 ls_print_str(ls_bit64 p, ls_bit64 n);

ls_bit64 nl(){
    ls_print_str("\n", 1);
    return 0;
}
