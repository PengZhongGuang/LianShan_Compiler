// ============================================================
// c07_module.ls —— 模块引入（import）
// ============================================================
// 依赖：c07_helper.ls（同目录）
//
// 覆盖：
//   1. import 兄弟模块
//   2. 跨模块 const 引用（HELPER_BASE）
//   3. 跨模块函数调用（helper_add / helper_answer）
//   4. 跨模块函数链式调用
//   5. 本模块自身 const 与跨模块 const 混用
// 期望退出码：100
// ============================================================

module main;

import c07_helper;

open const ls_bit64 LOCAL_BASE = 3;

ls_bit64 main(){
    ls_bit64 s = 0;

    // 跨模块 const
    s = s + HELPER_BASE;                  // 7

    // 本模块 const
    s = s + LOCAL_BASE;                   // 10

    // 跨模块函数
    s = s + helper_add(10);               // 27

    // 跨模块函数链式
    s = s + helper_add(helper_add(0));    // 41

    // 跨模块常量函数
    s = s + helper_answer();              // 83

    // 再用本地 const 和跨模块 const 混合
    s = s + LOCAL_BASE * HELPER_BASE;     // 83 + 21 = 104

    return s - 4;                         // 100
}
