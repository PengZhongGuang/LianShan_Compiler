module main;
// 期望退出码：8
// ★ 2026-12-11（BUG_首形参REQUIRE被误判为标签）：REQUIRE: 放【首参】也要能编译运行
ls_bit64 f:(REQUIRE:(b > 0) ls_bit64)b { return b + 5; }
ls_bit64 main:() {
    return f:3;
}
