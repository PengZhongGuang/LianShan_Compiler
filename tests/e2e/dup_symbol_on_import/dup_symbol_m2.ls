// dup_symbol_on_import 夹具：第二个导入方
module dup_symbol_m2;

import dup_symbol_shared;

open ls_bit64 dup_symbol_m2_use:(ls_bit64)x{
    return dup_symbol_shared_inc:x;
}
