// tests/e2e/296_param_count_max_ok.ls
// 目的：形参个数正好 11（上限）必须合法可运行（2026-11-22 §4.7）
// 期望退出码：66

module main;

ls_bit64 f:(ls_bit64)p0,(ls_bit64)p1,(ls_bit64)p2,(ls_bit64)p3,(ls_bit64)p4,(ls_bit64)p5,(ls_bit64)p6,(ls_bit64)p7,(ls_bit64)p8,(ls_bit64)p9,(ls_bit64)p10 {
    return p0 + p1 + p2 + p3 + p4 + p5 + p6 + p7 + p8 + p9 + p10;
}

ls_bit64 main:() {
    return f:1,2,3,4,5,6,7,8,9,10,11;
}
