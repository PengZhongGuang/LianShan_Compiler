// 323_same_open_fn_cross_module_err — 跨模块同名 open 函数 → 函数重复定义
//
// 背景（2026-12-17）：自举版 sema.ls:1641 注释说「不同模块允许同名函数
//   （符号 _<模块>_<函数名> 天然隔离）」→ 放行。实测 C 版不允许：同名函数
//   哪怕不同模块也报重复定义。
//
// ⚠️ 口径分歧（自举版有意为之，见 docs/自举版功能落后C版_汇总_2026-12-17.md §三#5）
//   本用例按 C 版口径写（期望编译失败）。若两边决定改成允许，则删本用例。
// 期望编译失败
//
// 夹具：t323/t323_a.ls 定义 open same；本文件也定义 open same
// 需要 --module-dir t323/ → 见 t323/run.sh 单独跑。

module main;

import t323_a;

open ls_bit64 same:(ls_bit64)x{ return x + 1; }

ls_bit64 main:(){
    return same:3;
}
