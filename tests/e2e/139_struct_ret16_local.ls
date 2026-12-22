// 回归（原「局部结构体栈槽重叠」Bug，2026-11-23 修复）：
//   ≤16 字节局部结构体按值返回，调用方立刻读并回写字段
// 期望退出码：171
//   期望：11*100 + 9*10 + 5 = 1195
//   旧 Bug：读到 11/11/11（CALL 落块抢走相邻槽）

module main;

bitGroup P { ls_bit64 a; ls_bit64 b; }

P mk:(ls_bit64)x {
    P t;
    t.a = x;
    t.b = x + 10;
    return t;
}

ls_bit64 main:() {
    P r = mk:1;
    ls_bit64 v1 = r.b;   // 11
    r.a = 9;
    ls_bit64 v2 = r.a;   // 9
    r.b = 5;
    ls_bit64 v3 = r.b;   // 5
    return v1 * 100 + v2 * 10 + v3;
}
