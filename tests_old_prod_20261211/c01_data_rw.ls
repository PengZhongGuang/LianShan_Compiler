// ============================================================
// c01_data_rw.ls —— 数据读写
// ============================================================
// 覆盖：
//   1. ls_bit64 / ls_bit32 / ls_bit16 / ls_bit8 各宽度读写
//   2. ls_bit64_symbol（有符号）读写与负数
//   3. 全局 const 读写
//   4. 局部变量声明 + 初始化 + 改写
//   5. 多变量连续赋值、交换
//   6. 常量表达式折叠结果
// 期望退出码：158
//   a=11 b=22 c=33 d=44 → 110；k=10*5=50 → 160；
//   +x(8)=168；-y(3)=165；+s(-7)=158
// ============================================================

module main;

open const ls_bit64 BASE = 10;
open const ls_bit64 STEP = 5;

ls_bit64 main(){
    // 各宽度读写
    ls_bit64 a = 1;
    ls_bit32 b = 2;
    ls_bit16 c = 3;
    ls_bit8  d = 4;

    a = a + 10;
    b = b + 20;
    c = c + 30;
    d = d + 40;

    // 有符号读写
    ls_bit64_symbol s = 0;
    s = 0 - 7;

    // 全局 const 参与运算
    ls_bit64 k = BASE * STEP;

    // 交换
    ls_bit64 x = 3;
    ls_bit64 y = 8;
    ls_bit64 t = x;
    x = y;
    y = t;

    // 累加全部
    ls_bit64 sum = a + b + c + d;
    sum = sum + k;
    sum = sum + x;
    sum = sum - y;
    sum = sum + s;
    return sum;
}
