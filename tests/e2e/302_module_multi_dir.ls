// 302_module_multi_dir — 多个模块搜索目录（module §1.2.6）
//
// 验证点：--module-dir 可重复，按命令行顺序搜索；
//   依赖分散在 moddir_a / moddir_b 两个目录里都能找到。
// 注意：run_tests.sh 固定不传 --module-dir，所以本用例在总套件里是 SKIP；
//   真实验证由 tests/e2e/run_multi_dir.sh 负责（它传两个 --module-dir，期望 33）。

module main;

import md_liba;
import md_libb;

ls_bit64 main:(){
    return (fa:) + fb:;
}
