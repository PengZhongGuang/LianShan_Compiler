module main;
// 期望退出码：6
// 传参契约 REQUIRE: 谓词成立 → 正常调用
ls_bit64 fun:(ls_bit64)x,p:(REQUIRE:(pp != 0 && x >= 0) ls_bit64*)pp{ return x + 1; }
ls_bit64 main:() {
    ls_bit64 arr[2] = 0;
    return fun:5,p:arr;
}
