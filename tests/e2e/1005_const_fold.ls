// tests/e2e/1005_const_fold.ls
// 测试：模块级 open const 常量表达式折叠
//   `open const` 初值不是字面量时（算术 / 位 / 引用前序 const），
//   --dump-ir 需要与 C 版一致地折叠成 MOV 立即数。
// 期望退出码：66  (A=3, B=30, C=(3+30)&63=33, 和=66)
//
module main;

open const ls_bit64 A = 1 + 2;
open const ls_bit64 B = A * 10;
open const ls_bit64 C = (A + B) & 63;

ls_bit64 main(){
    return A + B + C;
}
