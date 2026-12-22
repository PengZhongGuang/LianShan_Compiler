// 基本类型指针（单级）· *p 的值当地址
// 期望编译失败：指针禁止同级复制（*p 是值）
// 期望编译失败

module P;
extern ls_void ls_print_int(ls_bit64 x);
extern ls_bit64 ls_arena_init(ls_bit64 s);
extern ls_bit64 ls_alloc(ls_bit64 n);
ls_bit32 main(){
 ls_arena_init(1048576);
 ls_bit8  a = 3;
 const ls_bit16 b = 7;
 ls_bit32 c = 11;
 ls_bit64 d = 13;
 ls_bit32 *p = &a; ls_bit32 *p1 = *p; ls_print_int(p1[0]);
 return 0; }
