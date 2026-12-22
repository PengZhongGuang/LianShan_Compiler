// 基本类型指针（单级）· T *p1 = &p（取指针 p 自己地址 = 两个指针同一地址）
// 期望编译失败：复制指针地址的指针请用 `&*p`
module P;
extern ls_void ls_print_int(ls_bit64 x);
extern ls_bit64 ls_arena_init(ls_bit64 s);
ls_bit32 main(){
 ls_arena_init(1048576);
 ls_bit8  a = 3;
 ls_bit32 *p = &a; ls_bit32 *p1 = &p; ls_print_int(p1[0]);
 return 0; }
