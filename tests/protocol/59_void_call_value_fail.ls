// tests/protocol/59_void_call_value_fail.ls
//
// 测试：ls_void 函数的调用结果不能取值（2026-12-07 规范）
// 期望：编译失败（sema「函数 'funcA' 没有返回值，不能取其值」）
module main;

extern ls_bit64 ls_print_int(ls_bit64 v);

ls_void funcA:(ls_bit32)a {
    ls_print_int(a);
}

ls_bit64 main() {
    ls_bit32 a = 11;
    ls_bit32 b = funcA:a;   // 非法：funcA 没有返回值
    return b;
}
