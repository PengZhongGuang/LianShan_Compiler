// 强转 §2-#5 `ptr32 *q = m;` 为 ls_mem 指定数据类型（ls_mem* 自动降级为 T*）
// 期望退出码：0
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
 ptr32 *q = m;
 q[0] = 77;
 ls_bit64 v0 = q[0];
 ls_print_int(v0);
 return 0; }
