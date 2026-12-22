// 多级指针初始化 · T**** = &q3（第二铁律：&q3 禁止）
// 期望编译失败：复制指针地址的指针请用 `&*p`
module P;
extern ls_void ls_print_int(ls_bit64 x);
extern ls_bit64 ls_arena_init(ls_bit64 s);
ls_bit32 main(){
 ls_arena_init(1048576);
 ls_bit32 a = 3;
 ls_bit32 *p = &a;
 ls_bit32 **q2 = &*p;
 ls_bit32 ***q3 = &**q2;
 ls_bit32 ****q4 = &q3;
 return 0; }
