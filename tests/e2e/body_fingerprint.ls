// body_fingerprint — 「函数体指纹」固化用例（**索引/说明**，body_fingerprint/run.sh 驱动）
//
// 背景（2026-12-19，接 docs/立项_重名问题_架构级设计_2026-12-18.md）：
//   编译侧给每个函数算「函数体指纹」IrFunc.body_hash（FNV-1a 64 over 规范化 IR），
//   写进 .o 的 __TEXT,__lsfinger 段；链接器（LianShan_Linker）据此按
//   「同名 + 指纹」判：同指纹→同源副本(跳过) / 不同指纹→同名不同体(报 duplicate)。
//
// 本用例只做「固化」：
//   1) 编 body_fingerprint/fp_m1.ls 与 fp_m2.ls（都 import fp_shared）→ 两个 .o 都有 __lsfinger 段
//   2) 两份 .o 里 fp_shared_fp_shared_add 的指纹相同（同源一致）
//   3) 同名不同体 → 指纹不同；同结构不同名 → 指纹相同（vreg 规范化）
//
// ⚠️ 本文件**只是索引/说明**，不参与编译。
//   - 它**故意不写**「期望退出码：N」→ run_tests.sh 会 SKIP 它。
//   - 真正的判定在 run_cross_module.sh → body_fingerprint/run.sh。

module main;

import fp_m1;
import fp_m2;

ls_bit64 main:(){
    // 说明用：两个模块都 import fp_shared → 共享函数实体在两个 .o 里各有一份，
    // 但两份的 body_hash 相同（同源副本）。
    return 0;
}
