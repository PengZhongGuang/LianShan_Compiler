// 321_private_var_cross_module_err — 跨模块读非 open 变量 → check_ident 未定义
//
// 背景（2026-12-17）：自举版 check_expr（sema.ls:3624）查符号时没做 sym_vis 可见性判，
//   跨模块能读到别人模块的私有变量（还生成 lea __ls_g_gv）。C 版只认 open。
// 期望编译失败
//
// 夹具：t321/t321_a.ls 里 ls_bit64 gv（无 open）→ 本文件 import 后读 gv
// 需要 --module-dir t321/ → 见 t321/run.sh 单独跑。

module main;

import t321_a;

ls_bit64 main:(){
    ls_bit64 y = gv;
    return y;
}
