module main;
// 期望退出码：6
// 传参契约谓词含函数调用
ls_bit64 bumps = 0;
ls_bit64 bump:(ls_bit64)x { return x + 1; }
ls_bit64 fun:(ls_bit64)x,p:(REQUIRE:(pp != 0 && bump:(x + 0) > 0) ls_bit64*)pp{ return x; }
ls_bit64 main:() {
    ls_bit64 arr[2] = 0;
    ls_bit64 t = fun:5,p:arr;
    return t + 1;
}
