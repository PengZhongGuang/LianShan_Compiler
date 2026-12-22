// fp_shared — 函数体指纹用例夹具（共享模块）
// 两个模块（fp_m1 / fp_m2）都 import 本模块 → 两边 .o 里各带一份 fp_shared_add 实体，
// 「同名 + 同指纹」→ 链接器应视为同源副本（跳过、不报错）。
module fp_shared;

open ls_bit64 fp_shared_add:(ls_bit64)x {
    return x + 7;
}
