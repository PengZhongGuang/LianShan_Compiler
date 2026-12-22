// 测试：函数返回结构体指针（≥3 字段），调用方读第 0 字段
// 见 docs/BUG_结构体指针返回_第0字段读取错误.md
// 修复前：q.a 读到指针本身（堆地址），q.b/q.c 正确
// 期望退出码：6  （a+b+c = 1+2+3）

module main;
extern ls_mem * ls_alloc:(ls_bit64)n;

open bitGroup T {
    ls_bit64 a;
    ls_bit64 b;
    ls_bit64 c;
}

T * make:(ls_bit64)x{
    ls_mem *pm = ls_alloc:64;
    T *p = pm;
    p.a = x;
    p.b = 2;
    p.c = 3;
    return p;
}

ls_bit64 main:(){
    T *q = make:1;
    return q.a + q.b + q.c;
}
