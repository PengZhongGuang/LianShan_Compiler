// 基本类型指针（二级）· T **pp = &p; 两个指针持有同一地址
// 期望编译失败：复制指针地址的指针请用 `&*p`

module P;
extern ls_void ls_print_int(ls_bit64 x);
extern ls_bit64 ls_arena_init(ls_bit64 s);
ls_bit32 main(){
 ls_arena_init(1048576);
 ls_bit32 c = 11;
 ls_bit32 *p = &c;
 ls_bit32 **pp = &p; ls_print_int(**pp);
 return 0; }
