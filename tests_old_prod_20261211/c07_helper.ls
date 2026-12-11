// ============================================================
// c07_helper.ls —— c07_module 的依赖模块（测试用）
// ============================================================
// 提供：跨模块 const、跨模块函数
// ============================================================

module c07_helper;

open const ls_bit64 HELPER_BASE = 7;

// 跨模块函数：加基数
open ls_bit64 helper_add(ls_bit64 v){
    return v + HELPER_BASE;
}

// 跨模块函数：常量返回
open ls_bit64 helper_answer(){
    return 42;
}
