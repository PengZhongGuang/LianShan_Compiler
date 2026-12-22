module main;
// 编译参数: --strict-contract
// 期望退出码：6
// 期望：--strict-contract 下，open 函数带 ENSURE: 返回契约，规则满足
open ENSURE:(result >= 0) ls_bit64 addOne:(ls_bit64)x{ return x; }
ls_bit64 main:() { return addOne:6; }
