// 基本类型指针（单级）· T *p1 = &*p; 帽子少一级
// 期望编译失败：指针帽子数不匹配（第一铁律）

module P;
extern ls_void ls_print_int(ls_bit64 x);
extern ls_bit64 ls_arena_init(ls_bit64 s);
ls_bit32 main(){
 ls_arena_init(1048576);
 ls_bit32 c = 11;
 ls_bit32 *p = &c;
 ls_bit32 *p1 = &*p;
 return 0; }
