// 强转 §2-#4 `ptr64 **p1 = &*m;` —— m 是 ls_mem*（1 级），
// 报「* 数量与指针级数一致」（右侧 1 级，声明方 2 级）。期望编译失败
module P;
extern ls_void ls_print_int(ls_bit64 x);
extern ls_bit64 ls_arena_init(ls_bit64 s);
extern ls_mem *ls_alloc(ls_bit64 s);
bitNickName ls_bit64 ls_bit64_uintptr;
bitNickName ls_bit64_uintptr ptr64;
bitNickName ls_bit32 ptr32;
ls_bit32 main(){
 ls_arena_init(1048576);
 ls_bit32 a = 11;
 ls_bit64 b = 13;
 ls_bit64 *p = &a;
 ls_mem *m = ls_alloc(1024);
 ptr64 **p1 = &*m;
 return 0; }
