// 回归（原「局部结构体栈槽重叠」Bug 的 >16 字节分支，2026-11-23 修复）：
//   Q(32B) 多参数 + R(24B) 连续调用 + 返回值改写不串块
// 期望退出码：152（q=99+3+13+7=122, r=5+10+15=30, 合 152）

module main;

extern ls_void ls_print_int:(ls_bit64)x;

bitGroup Q { ls_bit64 a; ls_bit64 b; ls_bit64 c; ls_bit64 d; }
bitGroup R { ls_bit64 x; ls_bit64 y; ls_bit64 z; }

Q mkq:(ls_bit64)x,(ls_bit64)y {
    Q t; t.a = x; t.b = y; t.c = x + y; t.d = x - y;
    return t;
}
R mkr:(ls_bit64)x { R t; t.x = x; t.y = x * 2; t.z = x * 3; return t; }

ls_bit64 main:() {
    Q q = mkq:10,3;   // 10 3 13 7
    R r = mkr:5;       // 5 10 15
    ls_print_int:q.a; ls_print_int:q.b; ls_print_int:q.c; ls_print_int:q.d;
    ls_print_int:r.x; ls_print_int:r.y; ls_print_int:r.z;
    q.a = 99;
    // 校验和：10+3+13+7 + 5+10+15 + 99 = 162 ; 退出码 mod 256
    return q.a + q.b + q.c + q.d + r.x + r.y + r.z;
}
