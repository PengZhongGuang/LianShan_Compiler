// 回归（原「局部结构体栈槽重叠」Bug，2026-11-23 修复）：
//   结构体按值传参，函数内读字段；调用方实体不被改
//   期望 sum=7 → 7*100 + 4 = 704
// 期望退出码：192

module main;

bitGroup P { ls_bit64 a; ls_bit64 b; }

ls_bit64 sum:(P)p {
    return p.a + p.b;
}

ls_bit64 main:() {
    P q;
    q.a = 3;
    q.b = 4;
    ls_bit64 r = sum:q;
    return r * 100 + q.b;
}
