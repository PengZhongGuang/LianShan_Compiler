// tests/e2e/0227_global_struct_var_member.ls
// 目的：模块级结构体变量的成员读写（§1.30）
//   修复前报 未定义的变量 'p'
// p.x=3, p.y=4 → 7
// 期望退出码：7

module main;

bitGroup P { ls_bit64 x; ls_bit64 y; }
P p;

ls_bit64 main:(){
    p.x = 3;
    p.y = 4;
    return p.x + p.y;
}
