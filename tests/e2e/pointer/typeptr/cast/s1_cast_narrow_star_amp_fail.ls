// 强转 §2-#1 窄化强转 `(ptr32 *)&*p`：连山解析层报「强转后缺少表达式」，
// 等价写法 `(T *)(&*p)` 同样报错。C 编译通过但运行即崩（见 c/c_s1），
// 因为 `&*p` 被当成指针值本身（0xb）再转成二级指针。
// 期望编译失败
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
 ptr32 **p1 = (ptr32 *)&*p;
 return 0; }
