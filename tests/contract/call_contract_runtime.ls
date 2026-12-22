module main;
// 期望退出码：1
// 期望 stderr：contract violation: REQUIRE
// 传参契约运行期守卫：传 0 指针 → 守卫失败退出 1
ls_bit64 fun:(ls_bit64)x,p:(REQUIRE:(pp != 0) ls_bit64*)pp{ return x + 1; }
ls_bit64 main:() {
    ls_bit64 *nil = 0;
    return fun:5,p:nil;
}
