// tests/e2e/0226_global_ptr_var.ls
// 目的：模块级指针变量 ls_bit8 *gp;（§1.29）
//   修复前被当成函数原型 → expected '(', got ;
// 期望退出码：7

module main;

ls_bit8 *gp;
open ls_bit64 g = 7;

ls_bit64 main:(){
    gp = 0;
    return g;
}
