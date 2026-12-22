// tests/protocol/60_void_call_stmt_ok.ls
//
// 测试：ls_void 函数当独立语句调用合法（值不用）（2026-12-07 规范）
// 期望退出码：0
module main;

extern ls_void ls_print_int:(ls_bit64)v;

ls_void funcA:(ls_bit32)a {
    ls_print_int:a;
}

open ls_bit64 main:() {
    funcA:11;   // 独立语句，不取值 → 合法
    return 0;
}
