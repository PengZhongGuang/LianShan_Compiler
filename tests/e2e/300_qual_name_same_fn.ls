// 300_qual_name_same_fn — 限定名调用 + 跨模块同名函数（module §1.2.2 / §1.2.3）
//
// 验证点：
//   1) 两个模块各定义同名 open 函数 f —— 符号是 _qa_f / _qb_f，能共存
//   2) 限定名调用 a.f() / b.f() 各自解析到正确模块（不能都走第一个同名的）
// 期望退出码：33（11 + 22）

module main;

import qual_a;
import qual_b;

ls_bit64 main:(){
    // return (qual_a.f:10) + (qual_b.f:20);
    return (qual_a.f:10 + qual_b.f:20);
}
