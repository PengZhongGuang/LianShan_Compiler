// 319_extern_dup_cross_module_err — 跨模块重复 extern（C 版报「函数重复定义」）
//
// 背景（2026-12-17）：自举版 sema.ls:1641 对「不同模块同名函数」直接 return 0，
//   于是跨模块重复声明同一个 extern 被静默放过。C 版（本工程）是全局函数名唯一
//   → 报「函数重复定义」。
// 期望编译失败
//
// 夹具：t319/t319_a.ls 先声明 extern my_ext；主文件 import 后又声明一次。
// 需要 --module-dir t319/ → 见 t319/run.sh 单独跑。

module main;

import t319_a;

extern ls_bit64 my_ext:(ls_bit64)p;

ls_bit64 main:(){
    return 0;
}
