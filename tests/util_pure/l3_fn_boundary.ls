module main;
import util_pure;
extern ls_bit64 ls_print_int(ls_bit64 x);
extern ls_bit64 ls_print_ln();
ls_bit64 lit_ptr(ls_bit8 *s){ ls_bit64 sv = s; return sv; }
ls_bit64 main(){
    // str_eq: 等=1 不等=0 长度不等=0
    ls_print_int(str_eq(lit_ptr("abc"),3,lit_ptr("abc"),3)); ls_print_ln();
    ls_print_int(str_eq(lit_ptr("abc"),3,lit_ptr("abd"),3)); ls_print_ln();
    ls_print_int(str_eq(lit_ptr("abc"),3,lit_ptr("ab"),2)); ls_print_ln();
    // str_prefix: 命中=1 不命中=0 长度不足=0 等长=1
    ls_print_int(str_prefix(lit_ptr("abcdef"),6,lit_ptr("abc"),3)); ls_print_ln();
    ls_print_int(str_prefix(lit_ptr("abcdef"),6,lit_ptr("abd"),3)); ls_print_ln();
    ls_print_int(str_prefix(lit_ptr("ab"),2,lit_ptr("abc"),3)); ls_print_ln();
    ls_print_int(str_prefix(lit_ptr("abc"),3,lit_ptr("abc"),3)); ls_print_ln();
    // match_kw: 命中=1 不命中=0（只比前n字节）
    ls_print_int(match_kw(lit_ptr("elseX"),4,lit_ptr("else"),4)); ls_print_ln();
    ls_print_int(match_kw(lit_ptr("elsfX"),4,lit_ptr("else"),4)); ls_print_ln();
    return 0;
}
