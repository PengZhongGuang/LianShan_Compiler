// dup_symbol_on_import 夹具：共享模块
//   （被两个导入方 import → 函数实体在两边的 .o 里各有一份 = 重名的起点）
module dup_symbol_shared;

open ls_bit64 dup_symbol_shared_inc:(ls_bit64)x{
    return x + 1;
}
