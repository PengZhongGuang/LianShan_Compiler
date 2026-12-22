// 299_module_ctor — 模块构造器（module §1.2.9）
//
// 声明形式：open ls_void 名字(){}  —— 返回 ls_void、零参数、带 open。
// 语义等价 C 的 __attribute__((constructor))：在 main 之前自动调用。
// 期望退出码：42（main 返回构造器写入的值）

module main;

ls_bit64 g = 0;

open ls_void boot_init:(){
    g = 42;
    return;
}

ls_bit64 main:(){
    return g;
}
