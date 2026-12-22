// 补充：`(T *)(ls_mem *)pp` 嵌套强转报「expected ) , got ls_mem」。期望编译失败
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
 ls_bit64 **pp = &*p;
 ptr32 **t = (ptr32 *)(ls_mem *)pp;
 return 0; }
