// 326 夹具：a 模块的 open 全局变量
module t326_a;

open ls_bit64 gv;

open ls_bit64 fa326:(ls_bit64)x{
    gv = x;
    return 0;
}
