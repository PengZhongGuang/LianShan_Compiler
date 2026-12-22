// 数据类型指针 · 模块级指针变量（已知：初值 = &全局 写进 .data 错误）
module main;
ls_bit64 ga = 45;
ls_bit64 *gp = &ga;
ls_bit64 main(){
    return gp[0];          // 期望 45，实测垃圾地址→崩
}
