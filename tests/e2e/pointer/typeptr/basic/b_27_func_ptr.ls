// 基本类型指针（单级）· 函数指针（连山不支持）
module P;
extern ls_void ls_print_int(ls_bit64 x);
extern ls_bit64 ls_arena_init(ls_bit64 s);
extern ls_bit64 ls_alloc(ls_bit64 n);
ls_bit32 f3(ls_bit32 x){ return x; }
ls_bit32 main(){
 ls_arena_init(1048576);
 ls_bit32 (*fp)(ls_bit32) = f3;
 return 0; }
