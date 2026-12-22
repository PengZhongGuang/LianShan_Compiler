module main;
// 期望退出码：7
// 传参契约谓词可调用函数
ls_bit64 is_pos:(ls_bit64)x { return x > 0; }
ls_bit64 fun:(ls_bit64)x,p:(REQUIRE:(pp != 0 && is_pos:(x + 0) != 0) ls_bit64*)pp{ return x; }
ls_bit64 main:() {
    ls_bit64 arr[2] = 0;
    return fun:7,p:arr;
}
