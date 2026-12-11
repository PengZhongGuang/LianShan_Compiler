// tests/protocol/61_colon_first_param_label_fail.ls
//
// 测试：函数声明/实现的首形参不能带标签（2026-12-10 规范）
//   冒号形参首参必须紧跟 `:(类型)变量名`，写成 `ib:(...)`（标签在了首参位置）
//   属于非法书写。
// 期望：编译失败（parse error「该函数声明/实现不合法」）
module main;

open ls_bit64 func_ensure_cap:ib:(ls_bit64)ib{
    return ib;
}

open ls_bit64 main(){ return 0; }
