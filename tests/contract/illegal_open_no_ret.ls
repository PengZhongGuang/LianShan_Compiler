module main;
// 编译参数: --strict-contract
// 期望：编译失败（仅 --strict-contract）
// 期望 stderr：open 非 ls_void 函数必须写返回契约 return @(条件);
// 说明：无参数 → 规则 A 不触发，只触发规则 B
open ls_bit64 noParam() { return 5; }
ls_bit64 main() { return noParam(); }
