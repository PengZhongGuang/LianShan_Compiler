// tests/repro/member_cross_module_def.ls — 债 ⑤ 第一复现（仅结构体定义）
// 只放 open bitGroup 定义，不带任何访问函数。被 member_cross_module_main.ls import。
module member_cross_module_def;

open bitGroup Probe {
    ls_bit64 cap;
}
