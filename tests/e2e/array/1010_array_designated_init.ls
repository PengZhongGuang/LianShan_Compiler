// 测试：§9.20 C99 指定初始化器
//   a[5] = {[2]=5}      → a[2]=5，其余 0
//   b[6] = {[0]=1,[3]=7,[5]=9}
//   m[3][2] = {[1]={[1]=42}}
//   P p = {.y=7, .x=3}  成员指定
// 期望退出码：74

module main;

extern ls_bit64 ls_print_int:(ls_bit64)x;

bitGroup P { ls_bit64 x; ls_bit64 y; }

open ls_bit64 main:() {
    ls_bit64 a[5] = {[2] = 5};
    ls_bit64 b[6] = {[0]=1, [3]=7, [5]=9};
    ls_bit64 m[3][2] = {[1] = {[1] = 42}};
    P p = {.y = 7, .x = 3};

    ls_print_int:a[2];          // 5
    ls_print_int:a[0];          // 0
    ls_print_int:(b[0]+b[3]+b[5]); // 17
    ls_print_int:m[1][1];       // 42
    ls_print_int:p.x;           // 3
    ls_print_int:p.y;           // 7
    return a[2] + b[0] + b[3] + b[5] + m[1][1] + p.x + p.y;  // 5+1+7+9+42+3+7=74
}
