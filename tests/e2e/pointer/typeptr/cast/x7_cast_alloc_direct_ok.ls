// 补充：`(T *)ls_alloc(16)` 强转后接函数调用 — 唯一能过的强转写法。期望退出码：0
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
 ls_bit32 *q = (ls_bit32 *)ls_alloc(16);
 q[0] = 77;
 ls_print_int(q[0]);
 return 0; }
