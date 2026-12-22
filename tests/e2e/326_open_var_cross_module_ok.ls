// 326_open_var_cross_module_ok — open 变量跨模块可读写（正面用例）
//
// 背景：跟 321/322 成对（那两条是「非 open → 未定义」的反面）。
//   这里 gv 写了 open，跨模块读写必须允许 —— 防止把可见性检查写成「一律禁止」。
// 期望：退出码 9（写 9 再读回）—— 写法故意不用「期望退出码：N」，免得 run_tests.sh 当成普通用例跑（它不传 --module-dir 会 FAIL）
//
// ⚠️ 本用例需要 --module-dir tests/e2e/t326/（夹具 t326_a.ls 在 t326/ 里）。
//   run_tests.sh 固定不传 --module-dir —— 所以本文件**故意不写**「期望退出码：N」
//   （run_tests.sh 只认这个标记），跑到这里就 SKIP。
//   真正的判定在 run_cross_module.sh → t326/run.sh。

module main;

import t326_a;

ls_bit64 main:(){
    gv = 9;
    return gv;
}
