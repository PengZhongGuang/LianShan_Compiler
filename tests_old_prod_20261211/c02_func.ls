// ============================================================
// c02_func.ls —— 函数声明 / 实现 / 调用
// ============================================================
// 覆盖：
//   1. 无参函数
//   2. 单参 / 多参函数（含 8 个参数的上限内）
//   3. 带返回值的函数链式调用
//   4. 递归（阶乘 + 斐波那契）
//   5. ls_void 函数（无返回值）
//   6. 函数指针式传递（把函数结果当参数传）
//   7. 提前 return 的单分支
// 期望退出码：152
//   0 + 2 + 5 + 8 + 24 + 8 + 6 + 99 = 152
// ============================================================

module main;

ls_bit64 zero(){
    return 0;
}

ls_bit64 add1(ls_bit64 a){
    return a + 1;
}

ls_bit64 add2(ls_bit64 a, ls_bit64 b){
    return a + b;
}

// 8 个参数
ls_bit64 sum8(ls_bit64 a, ls_bit64 b, ls_bit64 c, ls_bit64 d,
              ls_bit64 e, ls_bit64 f, ls_bit64 g, ls_bit64 h){
    return a + b + c + d + e + f + g + h;
}

ls_bit64 fact(ls_bit64 n){
    or (n <= 1) {
        return 1;
    } or (1) {
        return n * fact(n - 1);
    };
}

ls_bit64 fib(ls_bit64 n){
    or (n < 2) {
        return n;
    } or (1) {
        return fib(n - 1) + fib(n - 2);
    };
}

ls_void nop(){
    or (1) {
        ls_bit64 dummy = 0;
        dummy = dummy + 0;
    };
}

ls_bit64 chain(ls_bit64 v){
    return add2(add1(v), zero());
}

ls_bit64 early(ls_bit64 v){
    or (v > 10) {
        return 99;
    };
    return v;
}

ls_bit64 main(){
    nop();

    ls_bit64 r = zero();
    r = r + add1(1);                 // 2
    r = r + add2(2, 3);              // 7
    r = r + sum8(1,1,1,1,1,1,1,1);   // 15
    r = r + fact(4);                 // 39
    r = r + fib(6);                  // 47
    r = r + chain(5);                // 53
    r = r + early(50);               // 152
    return r;
}
