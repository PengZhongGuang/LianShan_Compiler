// 321 夹具：a 模块有一个没有 open 的模块级变量
module t321_a;

ls_bit64 gv;

open ls_bit64 fa321:(ls_bit64)x{
    gv = x;
    return 0;
}
