// float_path_a.ls
// 旧 '@' 协议已废弃（2026-11-29）。本文件保留作回归：
//   断言旧写法必须**编译失败**并给出「@ 契约语法已废弃」提示。
// 期望：编译失败
module main;

ls_bit1_bit11_bit52 scale(ls_bit64 n){
    ls_bit1_bit11_bit52 r = 3.14;
    return r;
}

ls_bit64 main:(){
    ls_bit1_bit11_bit52 x = @scale(2);   // 路径 A：2 是全字面量，浮点返回
    ls_bit64 y = x * 10;            // F2I: 31
    return y - 20;                  // 11
}
