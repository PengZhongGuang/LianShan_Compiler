// ============================================================
// c03_types.ls —— 数据对象 / bitGroup / bitSort / bitNickName
// ============================================================
// 覆盖：
//   1. bitGroup 结构体：声明、实体定义、字段读写
//   2. bitGroup 指针 + 通过指针读写字段（pp.x）
//   3. 结构体指针作函数参数（入参 + 出参）
//   4. bitSort 枚举：显式值 / 自动递增 / 参与运算
//   5. bitNickName 类型别名：基础类型 / 指针别名
//
// 已知语言限制（生产/C/自举 三侧一致，非 bug）：
//   - 不支持嵌套成员访问 `r.tl.x` → "member base must be identifier"
//   - 结构体按值传参只传部分字段 → 用结构体指针传参
//   - 结构体作返回值字段丢失 → 用输出指针
//
// 期望退出码：145
// ============================================================

module main;

bitGroup Point {
    ls_bit64 x;
    ls_bit64 y;
}

bitGroup Pair {
    ls_bit64 a;
    ls_bit64 b;
}

bitSort Color {
    RED   = 1,
    GREEN = 2,
    BLUE  = 10
}

bitSort Auto {
    A,
    B,
    C
}

bitNickName ls_bit64 my_int;
bitNickName ls_bit64 *int_ptr;

// 结构体指针作参数（读）
ls_bit64 pair_sum(Pair *p){
    return p.a + p.b;
}

// 结构体指针作参数（写，输出）
ls_void pair_fill(Pair *p, ls_bit64 a, ls_bit64 b){
    p.a = a;
    p.b = b;
}

ls_bit64 main(){
    // 实体 + 字段读写
    Point p;
    p.x = 3;
    p.y = 4;

    // 指针访问字段
    Point *pp = &p;
    pp.x = 10;

    // 结构体指针出参
    Pair q;
    pair_fill(&q, 20, 30);

    // 类型别名
    my_int m = 7;
    ls_bit64 mv = 9;
    int_ptr ip = &mv;

    // 枚举参与运算
    ls_bit64 c = BLUE + GREEN + RED;   // 10 + 2 + 1 = 13
    ls_bit64 au = C;                   // 2

    ls_bit64 sum = 0;
    sum = sum + p.x;              // 10
    sum = sum + p.y;              // 14
    sum = sum + q.a;              // 34
    sum = sum + q.b;              // 64
    sum = sum + m;                // 71
    sum = sum + *ip;              // 80
    sum = sum + c;                // 93
    sum = sum + au;               // 95
    sum = sum + pair_sum(&q);     // 145
    return sum;
}
