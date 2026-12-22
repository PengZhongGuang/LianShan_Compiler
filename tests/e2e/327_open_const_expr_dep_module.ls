// 327_open_const_expr_dep_module — 依赖模块的 open const 表达式初值（正面用例）
//
// 背景（2026-12-18，汇编器 LSA 补内存操作数编码时踩到）：
//   自举版 main.ls:413-430「构建依赖模块 IR」的循环里**漏了 fold_module_consts**，
//   所以 import 的模块里 `open const X = <表达式>;` 折不成字面量 →
//   build_module 把它当模块级变量（gvar，`.zero 8`）→ 读出来恒 0。
//   C 版（本工程）sema.c:6030 的 fold_const_int 能算表达式 → 值正确。
//   见 LianShan_self_bootstrap/docs/自举版功能落后C版_汇总_2026-12-17.md §六 #7
//
// 期望：退出码 42（C_NEG=0-1 存低8位 → 255；C_SUM=1+2=3；C_LIT=7；
//   下面 main 用 3 组断言算出一个定值，任一错则退出码不同）
//
// 夹具：t327/t327_dep.ls（依赖模块，有带表达式初值的 open const）
// 需要 --module-dir t327/ → 见 t327/run.sh 单独跑。
// 故意不写「期望退出码：N」，免得 run_tests.sh 当成普通用例跑（它不传 --module-dir 会 FAIL）。

module main;

import t327_dep;

ls_bit64 main:(){
    ls_bit64 r = 0;
    or (C_SUM == 3) { r = r + 10; };
    or (C_LIT == 7) { r = r + 10; };
    // C_NEG = 0 - 1 → 按 ls_bit64 无符号：>= 0 恒真；用带上界判「= 2^64-1」
    or (C_NEG + 1 == 0) { r = r + 10; };
    // 另一组：C_SUM2 = C_SUM + 1 = 4
    or (C_SUM2 == 4) { r = r + 10; };
    or (C_NEG != 0) { r = r + 2; };
    return r;
}
