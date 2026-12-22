// 基本类型指针 · `&` 必须在首位：**&q2 非法，&**q2 合法
// 期望编译失败：取地址 `&` 必须在表达式首位
module P;
extern ls_void ls_print_int(ls_bit64 x);
extern ls_bit64 ls_arena_init(ls_bit64 s);
ls_bit32 main(){
 ls_arena_init(1048576);
 ls_bit32 c = 11;
 ls_bit32 *p = &c;
 ls_bit32 **pp = &*p;
 ls_bit32 ***ppp = **&pp;
 ls_print_int(***ppp);
 return 0; }
