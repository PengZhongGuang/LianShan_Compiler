// 基本类型指针（单级）· T *p1 = *&p（`&` 不在首位，非法）
// 期望编译失败：取地址 `&` 必须在表达式首位
module P;
extern ls_void ls_print_int(ls_bit64 x);
extern ls_bit64 ls_arena_init(ls_bit64 s);
ls_bit32 main(){
 ls_arena_init(1048576);
 ls_bit8  a = 3;
 ls_bit32 *p = &a; ls_bit32 *p1 = *&p; ls_print_int(p1[0]);
 return 0; }
