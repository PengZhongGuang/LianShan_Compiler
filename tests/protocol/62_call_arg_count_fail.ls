// tests/protocol/62_call_arg_count_fail.ls
//
// 测试：绑定式调用实参数量必须与形参数量一致（2026-12-10 规范）
//   func_add 有 2 个形参，调用只给 1 个 → 「被调函数实参数量不对」。
// 期望：编译失败（parse error「被调函数实参数量不对」）
module main;

open ls_bit64 func_add:(ls_bit64)cap,ib:(ls_bit64)x{ return cap + x; }

open ls_bit64 main(){
    ls_bit64 r = func_add:1;
    return r;
}
