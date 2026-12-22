// 320_import_extern_dup — import 之后又写同名 extern → 函数重复定义
//
// 背景（2026-12-17，汇编器 LSA 用 C 版编译时踩到）：
//   以前 LSA 的每个模块各自写 extern ls_bit64 ls_plat_*，
//   后来统一改成 import ls_platform;（ls_platform 里已声明这些 extern）。
//   如果 import 之后又自己写一遍同名 extern —— C 版报「函数重复定义」。
// 期望编译失败
//
// 夹具：ls_platform.ls 在 tests/e2e/t320/ 下，用 --module-dir 找。
// 直接编译本文件（不传 --module-dir）会报「找不到模块 ls_platform」——
//   这条用例需要像 run_multi_dir.sh 那样单独跑，见 t320/run.sh

module main;

import ls_platform;

extern ls_bit64 ls_plat_strlen:(ls_bit64)s;

ls_bit64 main:(){
    ls_bit64 n = 0;
    return n;
}
