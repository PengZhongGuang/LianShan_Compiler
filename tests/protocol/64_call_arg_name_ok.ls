// tests/protocol/64_call_arg_name_ok.ls
//
// 测试：绑定式调用数量对、名称对 → 合法（2026-12-10 规范）
//   func_add:(ls_bit64)cap,ib:(ls_bit64)x，调用 func_add:1,ib:2 → 1+2=3。
// 期望退出码：3
module main;

open ls_bit64 func_add:(ls_bit64)cap,ib:(ls_bit64)x{ return cap + x; }

open ls_bit64 main:(){
    ls_bit64 r = func_add:1,ib:2;
    return r;
}
