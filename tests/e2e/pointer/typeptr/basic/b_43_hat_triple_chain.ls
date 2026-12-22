// 基本类型指针（三级全链）· 严格写满 * 数
// 期望退出码：33
module P;
extern ls_void ls_print_int(ls_bit64 x);
extern ls_bit64 ls_arena_init(ls_bit64 s);
ls_bit32 main(){
 ls_arena_init(1048576);
 ls_bit32 c = 11;
 ls_bit32 *p = &c;
 ls_bit32 **pp = &*p;
 ls_bit32 ***ppp = &**pp;
 *p = 33;
 ls_print_int(***ppp);
 return 33; }
