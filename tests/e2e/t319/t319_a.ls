// 319 夹具：a 模块先声明 extern my_ext
module t319_a;

extern ls_bit64 my_ext:(ls_bit64)p;

open ls_bit64 fa319:(ls_bit64)x{
    return my_ext:x;
}
