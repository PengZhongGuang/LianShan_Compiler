// tests/e2e/295_param_count_over_limit_err.ls
// 目的：形参个数超过 11 必须编译报错（2026-11-22 定，§4.7 收紧）
//       C 没有硬上限，连山因调用约定可靠性定死 11。
// 期望编译失败

module main;

ls_bit64 f:(ls_bit64)p0,(ls_bit64)p1,(ls_bit64)p2,(ls_bit64)p3,(ls_bit64)p4,(ls_bit64)p5,(ls_bit64)p6,(ls_bit64)p7,(ls_bit64)p8,(ls_bit64)p9,(ls_bit64)p10,(ls_bit64)p11 {
    return p0 + p11;
}

ls_bit64 main:() {
    return f:1,2,3,4,5,6,7,8,9,10,11,12;
}
