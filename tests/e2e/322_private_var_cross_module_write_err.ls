// 322_private_var_cross_module_write_err — 跨模块写非 open 变量 → check_ident 未定义
//
// 背景（2026-12-17）：同 321（读），写也一样漏（自举版 check_expr 无 sym_vis 判）。
// 期望编译失败
//
// 夹具：t322/t322_a.ls 里 ls_bit64 gv（无 open）→ 本文件 import 后写 gv
// 需要 --module-dir t322/ → 见 t322/run.sh 单独跑。

module main;

import t322_a;

ls_bit64 main:(){
    gv = 7;
    return 0;
}
