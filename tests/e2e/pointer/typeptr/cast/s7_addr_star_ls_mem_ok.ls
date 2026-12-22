// 强转 §2-#7 `ptr32 *q = &*m;` —— `&` 写满 1 个 `*` 却接成 1 级指针？
// 实测：连山放行（m 是 ls_mem*，不戴类型帽子，不作级数比对），q 指向堆区首地址。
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
 ptr32 *q = &*m;
 q[0] = 0x01020304;
 q[1] = 5;
 ls_bit64 v0 = q[0];
 ls_print_int(v0);
 ls_bit64 v1 = q[1];
 ls_print_int(v1);
 return 0; }
