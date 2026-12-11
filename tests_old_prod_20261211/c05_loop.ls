// ============================================================
// c05_loop.ls —— loop 组合与使用
// ============================================================
// 覆盖：
//   1. 基本计数循环
//   2. 累加 / 累乘
//   3. 循环内嵌套循环
//   4. 循环内 or 提前返回
//   5. 条件为复合表达式
//   6. 步进非 1
//   7. 循环变量在循环外声明
//   8. 循环内改多个变量
// 期望退出码：100
// ============================================================

module main;

// 1..n 求和
ls_bit64 sum_to(ls_bit64 n){
    ls_bit64 s = 0;
    ls_bit64 i = 0;
    loop (; i <= n ; i = i + 1 ; ;) {
        s = s + i;
    };
    return s;
}

// 阶乘
ls_bit64 fact_iter(ls_bit64 n){
    ls_bit64 r = 1;
    ls_bit64 i = 1;
    loop (; i <= n ; i = i + 1 ; ;) {
        r = r * i;
    };
    return r;
}

// 嵌套循环
ls_bit64 nested_sum(ls_bit64 a, ls_bit64 b){
    ls_bit64 s = 0;
    ls_bit64 i = 0;
    loop (; i < a ; i = i + 1 ; ;) {
        ls_bit64 j = 0;
        loop (; j < b ; j = j + 1 ; ;) {
            s = s + 1;
        };
    };
    return s;
}

// 循环内提前返回
ls_bit64 first_square_gt(ls_bit64 t){
    ls_bit64 i = 0;
    loop (; i < 100 ; i = i + 1 ; ;) {
        or (i * i > t) {
            return i;
        };
    };
    return 0;
}

// 步进 3
ls_bit64 step3(ls_bit64 n){
    ls_bit64 s = 0;
    ls_bit64 i = 0;
    loop (; i < n ; i = i + 3 ; ;) {
        s = s + 1;
    };
    return s;
}

// 循环内改两个变量
ls_bit64 two_vars(ls_bit64 n){
    ls_bit64 a = 0;
    ls_bit64 b = 100;
    ls_bit64 i = 0;
    loop (; i < n ; i = i + 1 ; ;) {
        a = a + 1;
        b = b - 1;
    };
    return a * 10 + b;   // 若 n=5 → 50 + 95 = 145
}

ls_bit64 main(){
    ls_bit64 s = 0;
    s = s + sum_to(4);              // 10
    s = s + fact_iter(4);           // 34
    s = s + nested_sum(3, 4);       // 46
    s = s + first_square_gt(20);    // 51  (5*5=25>20)
    s = s + step3(10);              // 55  (0,3,6,9 → 4)
    s = s + two_vars(5) - 45;       // 55 + 145-45 = 155

    // 循环里累减回到 100
    ls_bit64 k = 0;
    loop (; k < 55 ; k = k + 1 ; ;) {
        s = s - 1;
    };
    return s;                       // 100
}
