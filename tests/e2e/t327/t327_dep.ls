// 327 夹具：依赖模块的 open const 表达式初值
module t327_dep;

open const ls_bit64 C_NEG  = 0 - 1;
open const ls_bit64 C_SUM  = 1 + 2;
open const ls_bit64 C_LIT  = 7;
open const ls_bit64 C_SUM2 = C_SUM + 1;

open ls_bit64 fa327:(ls_bit64)x{
    return x;
}
