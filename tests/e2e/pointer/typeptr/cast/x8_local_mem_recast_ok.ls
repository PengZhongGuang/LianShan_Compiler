// 补充：局部数组 buf 的指针，经 (T *) 转成另一宽度，读写正常（表尾 2 字节读到 5）。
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
 ls_bit64 buf[64];
 ls_bit64 *q0 = buf;
 ls_bit32 *q = (ls_bit32 *)q0;
 q[0] = 0x01020304;
 q[1] = 5;
 ls_print_int(q[0]);
 ls_print_int(q[1]);
 return 0; }
