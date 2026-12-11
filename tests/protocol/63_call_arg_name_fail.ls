// tests/protocol/63_call_arg_name_fail.ls
//
// 测试：绑定式调用实参标签名必须与形参标签名一致（2026-12-10 规范）
//   形参标签是 ib，调用写成了 ibs → 「被调函数实参名称不对」。
// 期望：编译失败（parse error「被调函数实参名称不对」）
module main;

open ls_bit64 func_add:(ls_bit64)cap,ib:(ls_bit64)x{ return cap + x; }

open ls_bit64 main(){
    ls_bit64 r = func_add:1,ibs:2;
    return r;
}
