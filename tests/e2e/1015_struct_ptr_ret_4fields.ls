// 测试：函数返回结构体指针（4 字段），调用方读全部字段（含第 0 个）
// 见 docs/BUG_结构体指针返回_第0字段读取错误.md 矩阵 #3
// 期望退出码：100 （10+20+30+40）

module main;
extern ls_mem * ls_alloc:(ls_bit64)n;

open bitGroup T4 {
    ls_bit64 a;
    ls_bit64 b;
    ls_bit64 c;
    ls_bit64 d;
}

T4 * make:(ls_bit64)x{
    ls_mem *pm = ls_alloc:64;
    T4 *p = pm;
    p.a = x;
    p.b = 20;
    p.c = 30;
    p.d = 40;
    return p;
}

ls_bit64 main:(){
    T4 *q = make:10;
    return q.a + q.b + q.c + q.d;
}
