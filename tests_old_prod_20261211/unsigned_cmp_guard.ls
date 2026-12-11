module main;
// 任务3 无符号比较隐患 —— 正法回归
//
// 验证：用 ls_bit64_symbol（有符号）的 -1 才能正确检测 < 0；
//       用 ls_bit64（无符号）的 -1 < 0 恒假（错）。
// 期望输出：
//   signed_detect=1   (ls_bit64_symbol v=-1; v<0 → 真)
//   unsigned_miss=0   (ls_bit64 v=0-1; v<0 → 恒假)

extern ls_bit64 ls_print_int(ls_bit64 x);
extern ls_bit64 ls_print_ln();

ls_bit64 signed_detect(){
    ls_bit64_symbol v = 0 - 1;
    or (v < 0) { return 1; };
    return 0;
}
ls_bit64 unsigned_miss(){
    ls_bit64 v = 0 - 1;
    or (v < 0) { return 1; };
    return 0;
}
ls_bit64 main(){
    ls_print_int(signed_detect()); ls_print_ln();
    ls_print_int(unsigned_miss()); ls_print_ln();
    return 0;
}
