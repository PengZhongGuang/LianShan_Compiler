// 332_dup_symbol_on_import — 「重名问题」最小复现（**文档 / 索引**，run_dup_symbol.sh 驱动）
//
// 背景（2026-12-18 立项：docs/立项_重名问题_架构级设计_2026-12-18.md）：
//   连山 `import` 的语义导致：任何一个 import 了模块 M 的 .o，都会把 M 里
//   带函数体的 open 函数**实体**打进 .o 的符号表。
//   于是「两个 .o 都 import 同一个模块」= 两个 .o 里都有同一批强符号，
//   链接期必然「重名」。这不是某个工程的功能 bug —— 是生态级架构议题。
//
// 本用例只做「复现 / 固化」，不做「修复」：
//   1) 用 GCC_ls_bin 分别 -c 编 dup_symbol_on_import/dup_symbol_m1.ls 与 dup_symbol_m2.ls
//   2) 断言两个 .o 的符号表里都有同一份共享函数的强定义符号（= 重名的实物证据）
//   3) 用 LianShan_Linker/LSL 把两个 .o 链起来 → 必须**不报错**
//      （现状：链接器 sym_merge_all「同名 skip，先到先赢」）
//   4) 顺带记录 clang ld 的「duplicate symbol」—— C 生态口径参照
//
// ⚠️ 本文件**只是索引/说明**，不参与编译。
//   - 它**故意不写**「期望退出码：N」→ run_tests.sh 会 SKIP 它。
//   - 真正的判定在 run_dup_symbol.sh → dup_symbol_on_import/run.sh。
//   - run_tests.sh 的 E2E_SKIP_DIRS 已把 dup_symbol_on_import 加入。

module main;

import dup_symbol_m1;
import dup_symbol_m2;

ls_bit64 main:(){
    // 说明用：两个模块都 import dup_symbol_shared → 共享函数实体在两个 .o 里各有一份
    return 0;
}
