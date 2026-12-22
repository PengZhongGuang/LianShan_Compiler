module main;
// 期望：运行期契约违例（REQUIRE b>0 被 -3 打破）
// 期望 stderr: contract violation
// ★ 2026-12-11（BUG_首形参REQUIRE被误判为标签）：首参 REQUIRE 运行期守卫必须生效
ls_bit64 f:(REQUIRE:(b > 0) ls_bit64)b { return b; }
ls_bit64 main:() {
    return f:-3;
}
