// 回归（原「局部结构体栈槽重叠」Bug，2026-11-23 修复）：
//   局部实体不逃逸，字段交错读写
//   期望：3*10000 + 12*100 + 30 = 31230
// 期望退出码：254

module main;

bitGroup P { ls_bit64 a; ls_bit64 b; }

ls_bit64 main:() {
    P t;
    t.a = 1;
    t.b = 2;
    ls_bit64 s1 = t.a + t.b;   // 3
    t.a = 10;
    ls_bit64 s2 = t.a + t.b;   // 12
    t.b = 20;
    ls_bit64 s3 = t.a + t.b;   // 30
    return s1 * 10000 + s2 * 100 + s3;
}
