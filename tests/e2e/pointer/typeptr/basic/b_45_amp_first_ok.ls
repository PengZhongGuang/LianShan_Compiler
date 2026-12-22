// 基本类型指针 · `&` 首位合法：&**pp 读根值
// 期望退出码：11
module P;
extern ls_void ls_print_int(ls_bit64 x);
extern ls_bit64 ls_arena_init(ls_bit64 s);
ls_bit32 main(){
 ls_arena_init(1048576);
 ls_bit32 c = 11;
 ls_bit32 *p = &c;
 ls_bit32 **pp = &*p;
 ls_bit32 ***ppp = &**pp;
 ls_print_int(***ppp);
 return 11; }
